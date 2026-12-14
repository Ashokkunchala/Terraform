# Day 23 — Moved Blocks

| Field | Value |
|---|---|
| **Day** | 23 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Days 16–22. |
| **Cost** | None. |
| **Working dir** | `practicals/05-rename-with-moved` |

## 1. Learning objectives

By the end you can:
1. Rename/move resources safely with `moved` so Terraform does not destroy+recreate.
2. Move resources into/out of modules and between `count`/`for_each` addresses.
3. Change a `count` to `for_each` (and vice versa) with `moved` and zero churn.
4. Explain when to remove `moved` blocks (after apply) versus keeping them.

## 2. Concept

### The problem

Terraform tracks by **address**. Rename the block or move it into a module and the address changes → Terraform wants to destroy the old and create the new. For stateful resources (DB, bucket) that's data loss.

### The solution: `moved`

```hcl
moved {
  from = aws_s3_bucket.old_name
  to   = aws_s3_bucket.logs
}

resource "aws_s3_bucket" "logs" {
  bucket = "myapp-prod-logs"
}
```

On apply, Terraform reports `has moved from ... to ...` and updates state **without** any create/destroy.

### Common moves

**Simple rename:**
```hcl
moved {
  from = terraform_data.a
  to   = terraform_data.b
}
```

**Into a module:**
```hcl
moved {
  from = terraform_data.app
  to   = module.service.terraform_data.app
}
```

**count → for_each:**
```hcl
moved {
  from = terraform_data.x[0]
  to   = terraform_data.x["web"]
}
moved {
  from = terraform_data.x[1]
  to   = terraform_data.x["api"]
}
```

**Module instance rename:**
```hcl
moved {
  from = module.old
  to   = module.new
}
```

### `moved` vs `state mv` (recap)

| | `moved` block | `state mv` |
|---|---|---|
| In code | yes (reviewed) | no |
| Reproducible | yes | no |
| Best for | planned refactors | emergency one-offs |

See Day 18 for the imperative path.

### When to keep `moved` (misconception #1)

`moved` blocks are **safe to leave in place** — they're idempotent (once the address matches, they're no-ops). Many teams keep them as documentation of the refactor. You may remove them after all environments (including long-lived branches) have applied, but keeping them is harmless. The real trap is removing a `moved` block *before* an environment has applied it → that environment will recreate.

### Refactor ordering (misconception #2)

`moved` must be applied **together with** the new resource definition in the same change. If you write the `moved` but forget to add the target resource block, Terraform errors that the target doesn't exist.

## 3. Hands-on build

```bash
cd practicals/05-rename-with-moved
terraform init -backend=false
terraform validate
```

Apply the `before/` config, then the `after/` config (per README):

```bash
# from before/
terraform apply -auto-approve
cd ../after
terraform init -backend=false
terraform plan      # expect "has moved", NO destroy/create
terraform apply -auto-approve
```

**Predict:** the `after` plan shows a move with no `-`/`+` on the resource. If you remove the `moved` block from `after`, the plan flips to destroy+create — prove it, then restore.

## 4. Real-time task

**Task:** Convert `count` to `for_each` with zero churn.
1. Create 3 resources with `count` and apply.
2. Refactor to `for_each = toset(["web","api","worker"])`.
3. Add three `moved` blocks mapping `[0]→["web"]`, `[1]→["api"]`, `[2]→["worker"]`.
4. `plan` must show three moves and **no** destroy/create.
5. Apply, then `state list` confirms keyed addresses.

Acceptance: zero churn; you can explain mapping indices to keys deterministically.

## 5. Mini-project

`practicals/23-moved-into-module/`:
- Start with a flat `terraform_data.app`.
- Refactor into `module.app` (resource address `module.app.terraform_data.app`).
- Add `moved { from = terraform_data.app; to = module.app.terraform_data.app }`.
- Plan shows `has moved`; apply; `state list` shows the module address.

Requirement: `fmt -check`, `validate`, plan shows move; document the before/after `state list`.

## 6. Break/fix lab

**Fault:** add a `moved` block but **forget** to declare the target resource.

**Symptom:** `Error: Moved object still exists` / "target address not found" style error, or the move can't be applied.

**Diagnosis:** read the error; confirm the `to` address exists in config.

**Root cause:** `moved` requires both the old address (in state) and the new address (in config).

**Fix:** add the target resource/module block that defines `to`, then re-plan.

## 7. Plan reasoning

Predict:
- Rename with `moved`: `has moved`, no create/destroy.
- Rename **without** `moved`: `-` old, `+` new.
- `count`→`for_each` with `moved` per index: N moves, no churn.
- `moved` with wrong `to`: error.
Write all four, then verify at least the first three.

## 8. Production notes

- **Use `moved` for every address change** — protects stateful resources (DB/buckets).
- **Ship the `moved` with the new definition** in the same PR; plan must show "has moved".
- **Keep `moved` blocks** until all envs/branches have applied; safe to retain.
- **Review for accidental `-/+`** on data resources — treat as a hard stop (Days 23/47/57).

## 9. Interview practice (answer aloud)

1. **Q:** What does a `moved` block do?
   **A:** Tells Terraform an old address now maps to a new address, so state is updated without destroy/create.
2. **Q:** `moved` vs `state mv`?
   **A:** `moved` is declarative, reviewed, reproducible; `state mv` is imperative and easy to miss.
3. **Q:** How do you convert `count` to `for_each` without churn?
   **A:** Add one `moved` per index mapping old `[i]` to the new key `["name"]`.
4. **Q:** Is it safe to leave `moved` blocks forever?
   **A:** Yes — they're idempotent no-ops once applied; they document refactors.
5. **Q (scenario):** A rename PR shows `-/+` on an RDS instance. Reviewer action?
   **A:** Reject; require a `moved` block and a plan showing `has moved`, not replacement.

## 10. Exit criteria & self-assessment

- [ ] Renamed a resource with `moved` (no churn).
- [ ] Moved into a module.
- [ ] Converted count→for_each with `moved`.
- [ ] Diagnosed a malformed `moved`.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 22](./day-22-module-versioning.md) · Next: [Day 24 — Import](./day-24-import.md)
- Practical: [`../practicals/05-rename-with-moved/`](../practicals/05-rename-with-moved/)
