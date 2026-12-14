# Day 12 — Functions

| Field | Value |
|---|---|
| **Day** | 12 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–11. |
| **Cost** | None. |
| **Working dir** | `practicals/03-conditions-and-dynamic` |

## 1. Learning objectives

By the end you can:
1. Use the most common built-in functions across categories (string, numeric, collection, encoding, filesystem, date, type).
2. Combine functions in `locals` and validations.
3. Explain why Terraform has no user-defined functions (only modules) and how to reuse logic with locals/modules.
4. Avoid the `timestamp()` / `uuid()` plan-churn trap.

## 2. Concept

### Function categories (the essentials)

| Category | Functions | Example |
|---|---|---|
| String | `format`, `join`, `split`, `replace`, `lower`, `upper`, `trimspace`, `startswith`, `regex` | `format("%s-%s", "a","b")` |
| Numeric | `min`, `max`, `abs`, `ceil`, `floor`, `sum`, `pow` | `max(1,3)` → `3` |
| Collection | `length`, `concat`, `merge`, `flatten`, `distinct`, `element`, `slice`, `keys`, `values`, `lookup`, `contains`, `compact` | `merge(a,b)` |
| Encoding | `jsonencode`, `jsondecode`, `base64encode`, `base64decode`, `yamlencode` | `jsonencode({a=1})` |
| Type | `toset`, `tolist`, `tomap`, `tostring`, `tonumber`, `tobool`, `type`* | conversions |
| Filesystem | `file`, `filebase64`, `fileexists`, `templatefile`, `pathexpand` | `file("x")` |
| Date/time | `timestamp`, `formatdate`, `timeadd` | **changes every run** |
| Hash/crypto | `md5`, `sha256`, `uuid`, `bcrypt` | checksums |

### `templatefile` — the right way to render files

```hcl
# templates/user_data.tpl
#!/bin/bash
echo "Hello ${name}" >> /var/log/hello.log

# main.tf
resource "terraform_data" "boot" {
  input = templatefile("${path.module}/templates/user_data.tpl", {
    name = var.user_name
  })
}
```

Prefer `templatefile` over string concatenation for multi-line scripts.

### The churn trap: `timestamp()` and `uuid()`

```hcl
locals {
  # BAD: changes every plan, forcing perpetual diffs
  bad = timestamp()
  # GOOD: stable value stored in state (changes only when inputs change)
  good = md5(jsonencode(var.inputs))
}
```

`timestamp()` is re-evaluated on every plan, so any resource argument using it shows a diff forever. Use `plantimestamp()` (stable during a single run) or hash known inputs instead.

### No user-defined functions

Terraform has **no** `function` keyword. Reuse logic via:
- `locals` for expressions within a module,
- child modules for reusable behaviour,
- provider/registry modules for shared patterns.

### Common misconceptions

- **"`file()` can read outside the module."** It's sandboxed to the working directory/module; use `path.module` and keep files inside.
- **"`merge` is deep."** `merge` is **shallow** — nested maps aren't recursively merged; the last key wins.
- **"`timestamp()` is deterministic."** It is not; it changes per run.

## 3. Hands-on build

```bash
cd practicals/03-conditions-and-dynamic
terraform init -backend=false
terraform validate
terraform plan
```

Add a `locals` block exercising functions and expose via outputs:

```hcl
locals {
  csv        = "web,api,worker"
  parts      = split(",", local.csv)         # ["web","api","worker"]
  joined     = join("-", local.parts)        # "web-api-worker"
  json       = jsonencode({ parts = local.parts })
  decoded    = jsondecode(local.json)
  total      = sum([1, 2, 3])
  nested_merge = merge({ a = { x = 1 } }, { a = { y = 2 } })  # shallow: a = {y=2}
}

output "functions_demo" {
  value = {
    parts = local.parts
    joined = local.joined
    decoded = local.decoded
    total = local.total
    shallow = local.nested_merge
  }
}
```

**Predict:** `local.nested_merge.a` loses `x` (shallow merge). Confirm in output.

## 4. Real-time task

**Task:** Render a user-data script with `templatefile`.
1. Create `templates/app.tpl` with `#!/bin/bash` and `echo "env=${env}"`.
2. Use `templatefile("${path.module}/templates/app.tpl", { env = var.environment })` in a `terraform_data.input`.
3. Apply and `terraform show` to confirm rendered content.

Acceptance: changing `environment` updates the rendered string; the file is read from inside the module.

## 5. Mini-project

`practicals/14-functions/main.tf`:
- Read `terraform.tfvars.example` with `file()` (or inline a JSON string).
- `jsondecode` it, `merge` with defaults, `jsonencode` back into an output.
- Compute `sha256` of the rendered content and expose it as a stable "version".
- Demonstrate the difference between `timestamp()` (changes) and a hash (stable) by planning twice.

Requirement: second `plan` after no changes shows **no diff** except where you intentionally used `timestamp()`.

## 6. Break/fix lab

**Fault:** use `timestamp()` directly in a resource argument.

**Symptom:** every `plan` shows `~ update in place` for that resource even with no config change.

**Diagnosis:** run `plan` twice; the timestamp differs. Grep for `timestamp()`.

**Root cause:** `timestamp()` is re-evaluated each plan.

**Fix:** replace with `plantimestamp()` (stable per run) or a hash of known inputs (`md5(jsonencode(...))`). Re-plan and confirm no diff.

## 7. Plan reasoning

Predict:
- `jsonencode`/`merge` of known values → known at plan.
- `file()` → known at plan (read during plan).
- `timestamp()` → new value each plan → perpetual diff.
- Function over an unknown resource attribute → `(known after apply)`.
Write predictions and confirm.

## 8. Production notes

- Avoid `timestamp()`/`uuid()` in resource arguments — causes permanent drift.
- Never use `file()`/`templatefile` to read secrets from disk; fetch secrets at runtime.
- Hash-based versioning (`sha256`) of rendered configs supports change detection without churn.
- Keep template files inside the module and reference with `path.module`.

## 9. Interview practice (answer aloud)

1. **Q:** Does Terraform support user-defined functions?
   **A:** No. Reuse logic with locals and modules; there is no function declaration.
2. **Q:** Why avoid `timestamp()` in resource attributes?
   **A:** It changes every plan, producing perpetual diffs/drift-like noise.
3. **Q:** What's the difference between `merge` and a deep merge?
   **A:** `merge` is shallow — top-level keys overwrite; nested maps aren't combined. You must merge nested pieces explicitly.
4. **Q:** How do you render a multi-line script with variables?
   **A:** `templatefile("${path.module}/x.tpl", { ... })`.
5. **Q (scenario):** A resource shows a diff on every plan with no code change. First suspicion?
   **A:** A non-deterministic function (`timestamp`, `uuid`) or a value derived from unstable data. Hash/plantimestamp or pin the source.

## 10. Exit criteria & self-assessment

- [ ] Used functions across several categories.
- [ ] Rendered a template with `templatefile`.
- [ ] Demonstrated and fixed the `timestamp()` churn.
- [ ] Explained shallow merge.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 11](./day-11-meta-arguments.md) · Next: [Day 13 — Data Sources](./day-13-data-sources.md)
- Practical: [`../practicals/03-conditions-and-dynamic/`](../practicals/03-conditions-and-dynamic/)
