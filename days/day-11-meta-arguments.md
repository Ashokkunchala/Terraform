# Day 11 — Meta-Arguments (count, for_each, depends_on, provider, lifecycle)

| Field | Value |
|---|---|
| **Day** | 11 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–10. |
| **Cost** | None. |
| **Working dir** | `practicals/02-for-each-vs-count` |

## 1. Learning objectives

By the end you can:
1. Choose between `count` and `for_each` and justify it with plan stability.
2. Use `count.index`, `each.key`, `each.value` correctly.
3. Use `depends_on` and `provider` meta-arguments, and know when `depends_on` is needed.
4. Explain the danger of `-target` and when meta-arguments cause replacement.

## 2. Concept

### count vs for_each (the central decision)

```hcl
# count — positional, keyed by index
resource "terraform_data" "by_count" {
  count = length(var.names)
  input = var.names[count.index]
}

# for_each — keyed by stable string
resource "terraform_data" "by_each" {
  for_each = toset(var.names)
  input    = each.value
}
```

| | `count` | `for_each` |
|---|---|---|
| Key | integer index | map key / set string |
| Reorder list | churns addresses | no churn (with map/set) |
| Remove middle item | shifts indices → churn | removes only that key |
| Best for | simple identical copies / a toggle (`count = var.enabled ? 1 : 0`) | resources with identity (names) |
| Access | `count.index` | `each.key`, `each.value` |

**Rule:** if each instance has a meaningful identity (a name), use `for_each`. Use `count` for "0 or 1" toggles and truly identical, order-insensitive copies.

### The "toggle" pattern

```hcl
resource "aws_cloudwatch_log_group" "this" {
  count = var.create ? 1 : 0
  name  = "/app/${var.name}"
}
```

You then reference `aws_cloudwatch_log_group.this[0].arn`. This index-based reference is the price of `count`.

### depends_on (explicit dependency)

```hcl
resource "aws_iam_role_policy_attachment" "attach" {
  # ...
}

resource "terraform_data" "app" {
  depends_on = [aws_iam_role_policy_attachment.attach]
  input      = "start"
}
```

- `depends_on` creates an edge even when there is no attribute reference.
- Use sparingly — it hides dependencies a reviewer can't see in the data flow.
- Never use it to "fix" a data source that needs an argument; reference the argument instead.

### provider meta-argument

```hcl
resource "aws_s3_bucket" "replica" {
  provider = aws.west   # use an aliased provider (Day 04)
  bucket   = "myapp-replica"
}
```

### Modules and meta-arguments

`count`/`for_each` apply to `module` blocks too:

```hcl
module "site" {
  source   = "../modules/site"
  for_each = toset(["dev", "prod"])
  env      = each.key
}
```

Approach with care: per-instance module state still lives in the same root unless you split roots (Day 19).

### Common misconceptions

- **"`count` and `for_each` are interchangeable."** They are not; identity semantics differ and drive churn.
- **"`depends_on` is required for ordering."** References order almost everything; `depends_on` is for hidden edges only.
- **"`for_each` over a list works."** It needs a map or `set(string)` (Day 08).

## 3. Hands-on build

```bash
cd practicals/02-for-each-vs-count
terraform init -backend=false
terraform validate
terraform plan
```

Add both forms and compare plans:

```hcl
variable "names" {
  type    = list(string)
  default = ["web", "api", "worker"]
}

resource "terraform_data" "counted" {
  count = length(var.names)
  input = var.names[count.index]
}

resource "terraform_data" "keyed" {
  for_each = toset(var.names)
  input    = each.value
}
```

Apply. Then change the list to `["web","worker"]` (remove middle) and run `plan`: observe `counted[1]`/`counted[2]` churn while `keyed["api"]` is the only destroy.

## 4. Real-time task

**Task:** Refactor a `count`-based list into `for_each` **without** recreating anything.
1. Create resources with `count`.
2. Convert to `for_each` keyed by name.
3. Add `moved` blocks mapping `counted[0]`→`keyed["web"]`, `counted[1]`→`keyed["api"]`, `counted[2]`→`keyed["worker"]`.
4. `plan` should show `has moved` and **no** destroy/create.

Acceptance: zero churn on the refactor — the definitive proof you understand address identity.

## 5. Mini-project

`practicals/13-meta-arguments/main.tf`:
- A module called with `for_each` over environments `{dev, prod}`.
- Each module instance creates a `terraform_data` named by `each.key`.
- A `count`-based optional resource gated by `var.enable_extra`.
- Demonstrate removing `prod` from the map destroys only `prod`.

Verify with `state list` before/after removing an environment.

## 6. Break/fix lab

**Fault:** use `for_each = var.names` where `names` is a `list(string)`.

**Symptom:** `The given "for_each" argument value is unsuitable: ... must be a map, or set of strings`.

**Diagnosis:** confirm the variable type; error is explicit.

**Root cause:** list isn't a valid `for_each` type.

**Fix:** `for_each = toset(var.names)` or build a map.

## 7. Plan reasoning

Predict for each change:
- Add element to a `for_each` set: one create.
- Remove element: one destroy (only that key).
- Reorder a `for_each` set: **no diff**.
- Reorder a `count` list: index churn.
- Toggle `count = 0 → 1`: create index `[0]`.
Write predictions then verify.

## 8. Production notes

- Prefer `for_each` for named resources — avoids churn and review noise.
- `count` toggles create index-based references (`[0]`) that break if you later need two; consider `for_each` even for toggles if identity matters.
- Never use `-target` in normal workflow; it can leave the graph inconsistent (Day 02).
- Large `for_each` maps can slow plans; keep provider calls batched.

## 9. Interview practice (answer aloud)

1. **Q:** count vs for_each — how do you choose?
   **A:** If instances have stable identity/names, use `for_each` (map/set). Use `count` for identical copies or 0/1 toggles where index semantics are acceptable.
2. **Q:** Why does removing the middle list element churn a `count` resource?
   **A:** Addresses are index-based; removing element 1 shifts element 2 to index 1, so Terraform sees changed resources.
3. **Q:** When is `depends_on` justified?
   **A:** When a dependency exists only at runtime and isn't expressed by an attribute reference (e.g., IAM policy propagation before a workload starts).
4. **Q:** Can you use `for_each` on a module?
   **A:** Yes; instances are keyed and referenced as `module.x["key"]`.
5. **Q (scenario):** After refactoring `count`→`for_each`, plan shows destroy/create everywhere. What did you miss?
   **A:** `moved` blocks. Add `moved` mappings from old index addresses to new keys so Terraform treats them as the same objects.

## 10. Exit criteria & self-assessment

- [ ] Used both `count` and `for_each` with correct accessors.
- [ ] Demonstrated churn vs no-churn on edits.
- [ ] Refactored count→for_each with `moved` and zero churn.
- [ ] Explained when `depends_on` is needed.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 10](./day-10-for-expressions.md) · Next: [Day 12 — Functions](./day-12-functions.md)
- Practical: [`../practicals/02-for-each-vs-count/`](../practicals/02-for-each-vs-count/), [`../practicals/05-rename-with-moved/`](../practicals/05-rename-with-moved/)
