# Day 09 — Expressions

| Field | Value |
|---|---|
| **Day** | 09 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–08. |
| **Cost** | None. |
| **Working dir** | `practicals/03-conditions-and-dynamic` |

## 1. Learning objectives

By the end you can:
1. Use conditionals (`? :`), logical operators, and comparisons.
2. Use splat expressions and the `[...]` / `{...}` index syntax.
3. Explain short-circuit evaluation and how to guard optional attributes with `try`/`can`.
4. Read complex expressions in existing code without confusion.

## 2. Concept

### Ternary conditional

```hcl
locals {
  size = var.environment == "prod" ? "m5.large" : "t3.micro"
  ha   = var.environment != "dev"  ? true : false
}
```

Only one branch is evaluated lazily *after* the condition, but both branches must type-check consistently where the type is inferred.

### Operators

| Operator | Meaning |
|---|---|
| `!`, `-` | not, negation |
| `*`, `/`, `%` | arithmetic |
| `+`, `-` | arithmetic |
| `> >= < <=` | comparison |
| `== !=` | equality |
| `&&` | logical AND |
| `||` | logical OR |
| `? :` | conditional |

`&&` and `||` short-circuit: `false && (dangerous)` doesn't evaluate the right side.

### Splat expressions

```hcl
# given: var.servers = [{id="a"},{id="b"}]
locals {
  ids       = var.servers[*].id          # ["a","b"]
  first_id  = var.servers[0].id          # "a"
  maybe_ids = try(var.servers[*].id, []) # [] if servers is null
}
```

`[*]` maps an attribute across a list and tolerates null (returns `[]`). Very common for resources with `count`.

### Indexing and lookup

```hcl
locals {
  a = local.tags["Environment"]            # index by key
  b = try(local.tags["Missing"], "unknown")
  c = lookup(local.tags, "Missing", "dflt") # map-safe lookup
}
```

### Optional attribute guarding

```hcl
# only set an argument when a value exists
locals {
  maybe_ami = try(var.ami_id, null)
}

resource "terraform_data" "x" {
  input = local.maybe_ami != null ? { ami = local.maybe_ami } : {}
}
```

### Common misconceptions

- **"`condition ? a : b` requires both sides same type."** The inferred type must be consistent; mixing incompatible types errors.
- **"Splat works on any object."** `[*]` is for lists/sets; for a single object use normal `.attr`.
- **"`lookup` and index are the same."** Index errors on a missing key; `lookup` returns a default.

## 3. Hands-on build

```bash
cd practicals/03-conditions-and-dynamic
terraform init -backend=false
terraform validate
terraform plan
```

Read the file and identify every ternary and dynamic block. Then add:

```hcl
output "chosen" {
  value = var.environment == "prod" ? "HA" : "single-AZ"
}
```

Apply and toggle `-var="environment=prod"` vs `dev`; confirm the output flips without resource churn if the resource doesn't use `local.chosen`.

## 4. Real-time task

**Task:** Make a resource's map safe under null input.
1. Declare `variable "extras" { type = map(string); default = null }`.
2. `local.tags = merge({ Project = "demo" }, var.extras == null ? {} : var.extras)`.
3. Pass `-var 'extras=null'` and confirm no error; pass a real map and confirm merge.

Acceptance: both runs succeed; the merged tag map is correct in `terraform output`.

## 5. Mini-project

`practicals/11-expressions/main.tf`:
- Given a list of `{name, public}` objects, compute `public_names = [for o in var.objs : o.name if o.public]`.
- Compute `default_name = try(var.objs[0].name, "none")`.
- Expose `first_public` via a nested conditional.
- Add validation that `length(var.objs) >= 1`.

Requirement: `fmt -check`, `validate`, `plan`, `apply`, `destroy` all pass; no cloud.

## 6. Break/fix lab

**Fault:** `value = var.objs[0].name` when `var.objs` is an empty list.

**Symptom:** `Invalid index` / `Index out of range`.

**Diagnosis:** the index `[0]` doesn't exist on an empty list.

**Root cause:** no guard for empty collections.

**Fix:** use `try(var.objs[0].name, "none")` or `length(var.objs) > 0 ? var.objs[0].name : "none"`.

## 7. Plan reasoning

For a conditional that selects between two **known** values, the plan shows the resolved value. For a conditional on an **unknown** value (e.g., a resource attribute not yet created), the result is `(known after apply)`. Predict which of your outputs are unknown at plan time.

## 8. Production notes

- Guard optional/unknown values to avoid plan-time crashes in fresh environments (where resources don't exist yet).
- Prefer `try`/`lookup` over raw indexing for inputs that may be incomplete.
- Keep expressions readable; deeply nested ternaries are a code smell — use `locals` to name intermediate results.
- Unknown forced values can cause "inconsistent plan" surprises; keep conditionals on known inputs where possible.

## 9. Interview practice (answer aloud)

1. **Q:** How does short-circuit evaluation help?
   **A:** `&&`/`||` avoid evaluating the second operand when unnecessary, preventing errors like dereferencing null in a guarded branch.
2. **Q:** What does `[*]` do?
   **A:** A splat applies an attribute access across every element of a list, returning a list; it tolerates null by yielding `[]`.
3. **Q:** `try` vs `lookup` vs index?
   **A:** Index errors if missing; `lookup` gives a default for maps; `try` catches any evaluation error across a chain.
4. **Q:** Why can a conditional produce `(known after apply)`?
   **A:** If it depends on a value only known after resource creation, Terraform can't resolve it at plan time.
5. **Q (scenario):** Fresh environment plan crashes on `var.list[0]`. Fix?
   **A:** Guard with `length(var.list) > 0` or `try(var.list[0], null)`; never assume collections are populated.

## 10. Exit criteria & self-assessment

- [ ] Used conditionals, comparisons, and logical operators.
- [ ] Used splat and safe indexing.
- [ ] Guarded a null/empty input.
- [ ] Predicted known vs unknown plan values.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 08](./day-08-types.md) · Next: [Day 10 — For Expressions](./day-10-for-expressions.md)
- Practical: [`../practicals/03-conditions-and-dynamic/`](../practicals/03-conditions-and-dynamic/)
