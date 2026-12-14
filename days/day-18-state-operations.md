# Day 18 — State Operations

| Field | Value |
|---|---|
| **Day** | 18 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Days 16–17. |
| **Cost** | None (cloud-free lab). |
| **Working dir** | `practicals/05-rename-with-moved` |

## 1. Learning objectives

By the end you can:
1. Use `state list`, `state show`, `state mv`, `state rm`, and `state pull/push` safely.
2. Move a resource between addresses with `state mv` and understand its risks versus `moved`.
3. Recover from a "resource already exists" failure via state adoption.
4. Explain when to use `-replace` versus `taint`, and why `taint` is discouraged.

## 2. Concept

### State command toolbox

| Command | Purpose | Risk |
|---|---|---|
| `state list` | list addresses | none |
| `state show ADDR` | show attributes | none |
| `state mv SRC DST` | re-address a resource | High if DST collides; prefer `moved` |
| `state rm ADDR` | forget (doesn't delete real object) | Orphans resource; high |
| `state pull` | print remote state to stdout | Contains secrets |
| `state push FILE` | overwrite remote state | Very high; wrong lineage can corrupt |
| `state replace-provider OLD NEW` | change provider source | Medium |

### `state mv` vs `moved` block (the key distinction)

- **`moved` block** — declarative, version-controlled, reviewed in the PR, runs automatically on apply. **Preferred.**
- **`state mv`** — imperative one-off CLI operation, not recorded in code, can be missed by teammates/CI. Use only for ad-hoc recovery, then update code.

```bash
# equivalent to a moved block, but imperative:
terraform state mv terraform_data.old terraform_data.new
```

### Adopting an existing object (avoid "already exists")

If a resource exists in the cloud but not in state, `apply` fails with `already exists`. Adopt it:

```bash
# imperatively (simple):
terraform import aws_s3_bucket.site my-app-bucket

# declaratively (preferred, TF >= 1.5):
# in config:
import {
  to = aws_s3_bucket.site
  id = "my-app-bucket"
}
```

Then align config until `plan` is clean (Day 24 covers import deeply).

### Replace vs taint

- `terraform apply -replace=ADDR` — tells Terraform to destroy+recreate that one instance this run. Explicit, safe, targeted.
- `terraform taint ADDR` — marks a resource for replacement, persisted in state until applied. **Deprecated** in favour of `-replace`.

### Common misconceptions

- **"`state mv` updates the real resource."** It only re-addresses in state; the cloud object is untouched.
- **"`state rm` deletes the object."** It only forgets; the real object stays (and may keep billing).
- **"`state push` is safe."** Wrong/old state can corrupt tracking; always back up (`state pull > backup`) and verify `lineage`/`serial`.

## 3. Hands-on build

```bash
cd practicals/05-rename-with-moved
terraform init -backend=false
terraform validate
terraform plan
```

The practical has `before/` and `after/` demonstrating a safe rename. Follow the README: apply `before`, then apply `after` (which uses `moved`) and observe **no destroy/create** — only "has moved".

Now practice `state mv` on a scratch copy:

```bash
terraform apply -auto-approve
terraform state list
terraform state mv terraform_data.old terraform_data.renamed
terraform state list
terraform plan
```

**Predict:** `plan` after `state mv` shows no changes if you also renamed the block in config; if config still uses the old address, plan shows create new + (the moved one unmanaged). Explain the mismatch.

## 4. Real-time task

**Task:** Recover a "forgotten" resource.
1. Apply a `terraform_data`.
2. `terraform state rm terraform_data.x` (forget).
3. `terraform plan` shows it will be created.
4. Instead of creating, re-import it (cloud-free analogue: `terraform state mv` from a backup, or `terraform import terraform_data.x <id>` for `terraform_data` using its stored id from a state backup).
5. Confirm `plan` is clean.

Acceptance: you demonstrate the adopt/reconcile loop and explain why import requires config to match.

## 5. Mini-project

`practicals/18-state-ops/README.md` (runbook) + `main.tf`:
- Create two resources.
- Document step-by-step `state mv` of one into a module address (`module.x.resource.y`) — or simulate with nested paths.
- Document `state pull`/backup and restore.
- Record the exact commands and the before/after `state list`.

Deliverable: a tested runbook with a warning that `state mv` is imperative and must be mirrored in code with `moved`.

## 6. Break/fix lab

**Fault:** `terraform state mv terraform_data.a terraform_data.b` where `terraform_data.b` already exists in state.

**Symptom:** `Destination address ... is already in use` / inconsistent state after a partial move.

**Diagnosis:** `state list` shows both; the move either fails or creates ambiguity.

**Root cause:** destination address collision.

**Fix:** `state mv` the existing `b` out of the way first, or (better) use a `moved` block and let Terraform manage it. Re-run `plan` to confirm one address per object.

## 7. Plan reasoning

Predict each case precisely:
- `state mv` old→new + config renamed: plan clean.
- `state mv` old→new + config unchanged: plan shows a create (new address not in state) and the moved address as unmanaged/absent.
- `state rm`: plan shows a create (forgot).
Write the three outcomes, then verify.

## 8. Production notes

- **Prefer declarative `moved`/`import` over CLI state surgery** — auditable and reproducible.
- **Back up before risky ops:** `terraform state pull > backup.tfstate` (store securely, never commit).
- **Never `state push` a stale file** — lineage/serial mismatch can wipe tracking.
- **`state rm` orphans real resources** — they keep existing and billing; delete manually or re-import.
- Restrict `state mv/rm/push` permissions to break-glass roles in CI.

## 9. Interview practice (answer aloud)

1. **Q:** `state mv` vs `moved` block?
   **A:** `moved` is declarative, reviewed, and version-controlled; `state mv` is an imperative one-off, easy to miss and not in code.
2. **Q:** How do you adopt existing infrastructure?
   **A:** `import` block (preferred) or `terraform import`, then reconcile config until the plan is clean.
3. **Q:** What does `state rm` do to the real resource?
   **A:** Nothing — it forgets it in state; the object stays and becomes unmanaged.
4. **Q:** `-replace` vs `taint`?
   **A:** `-replace=ADDR` is explicit and targeted for one run; `taint` persists a replace flag in state and is deprecated.
5. **Q (scenario):** Apply fails because a bucket "already exists." Safe fix?
   **A:** Do not delete it. Add an `import` block matching the bucket, reconcile config (and any tag/attribute differences) until plan is clean, then apply.

## 10. Exit criteria & self-assessment

- [ ] Used `state list/show/mv/rm` safely.
- [ ] Demonstrated `moved` vs `state mv`.
- [ ] Adopted a forgotten resource.
- [ ] Explained `-replace` vs `taint`.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 17](./day-17-remote-state.md) · Next: [Day 19 — Environments](./day-19-environments.md)
- Practical: [`../practicals/05-rename-with-moved/`](../practicals/05-rename-with-moved/)
