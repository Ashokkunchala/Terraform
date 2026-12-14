# Day 08 — Types

| Field | Value |
|---|---|
| **Day** | 08 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–07. |
| **Cost** | None. |
| **Working dir** | `practicals/02-for-each-vs-count` |

## 1. Learning objectives

By the end you can:
1. Use primitive, collection, and structural types correctly.
2. Choose `list` vs `set` vs `map` and explain why the choice affects `for_each` and plans.
3. Convert between types with `tolist`, `toset`, `tomap`, `tostring`, `tonumber`, `try`, `can`.
4. Diagnose type-mismatch errors.

## 2. Concept

### Type categories

| Category | Types | Notes |
|---|---|---|
| Primitive | `string`, `number`, `bool` | `number` is arbitrary precision |
| Collection | `list`, `set`, `map` | homogeneous element type |
| Structural | `object`, `tuple` | heterogeneous; may have distinct element types |
| Special | `any`, `null` | `any` = dynamic; `null` = "unset" |

### list vs set vs map (the important one)

```hcl
list(string)  # ordered, duplicates allowed → index [0],[1]; unstable with count
set(string)   # unordered, unique       → use with for_each as strings
map(string)   # key→value, keys stable  → best for for_each
```

- `count` indexes by **position**, so a list reorder reintroduces churn.
- `for_each` keys by **string**, so `set(string)` or `map(...)` gives stable identity.
- `set` de-duplicates automatically — good for names, bad if you must preserve order.

### Structural types

```hcl
variable "db" {
  type = object({
    engine  = string
    size    = string
    multi_az = optional(bool, true)   # optional with default (TF >= 1.3)
  })
}

variable "pair" {
  type = tuple([string, number])
}
```

`object` requires listed attributes (unless `optional`); `tuple` requires exact element types/positions. Prefer `object` for config, `map(object(...))` for collections of config.

### Conversions and safe access

```hcl
locals {
  n      = tonumber("42")               # 42
  s      = tostring(42)                 # "42"
  m      = tomap({ a = "1", b = "2" })  # map(string)
  l      = tolist(["b", "a"])           # list(string)
  st     = toset(["b", "a", "b"])       # {"a","b"} (deduped, unordered)
  safe   = try(var.maybe.value, "default")
  exists = can(var.maybe.value)         # bool
}
```

- `try()` returns the first expression that doesn't error → safe cascading defaults.
- `can()` returns true/false → good for validations.

### Common misconceptions

- **"Sets preserve order."** No — sets are unordered; never rely on order. Use a list if order matters, but then avoid `count`.
- **"`any` is a type."** It's a placeholder that becomes concrete on first use; avoid it in module requires because it weakens validation.
- **"Numbers are floats."** `number` is arbitrary-precision decimal; `1/2` is `0.5`, not integer division.

## 3. Hands-on build

```bash
cd practicals/02-for-each-vs-count
terraform init -backend=false
terraform validate
terraform plan
```

Read the `for_each` and `count` examples. Change a `set` element order and confirm the plan is **unchanged** (sets ignore order), then change a list order used by `count` and observe the addresses shift.

Add outputs demonstrating conversions:

```hcl
output "as_to_show" {
  value = {
    set  = toset(["b", "a", "b"])
    list = tolist(["b", "a", "b"])
    map  = tomap({ x = "1" })
  }
}
```

Apply and inspect `terraform output -json as_to_show`.

## 4. Real-time task

**Task:** Convert a `list(object)` into a `map(object)` keyed by name to enable stable `for_each`.
1. Start with `local.servers = [{name="web"}, {name="api"}]`.
2. Build `local.by_name = { for s in local.servers : s.name => s }`.
3. Use `for_each = local.by_name` on a `terraform_data` resource.
4. Reorder the list and confirm **no** resource churn.

Acceptance: reordering input produces an empty diff, proving stable keys.

## 5. Mini-project

In `practicals/10-types/main.tf` define:
- `variable "ports"` of type `set(number)` with validation `alltrue([for p in var.ports : p > 0 && p < 65536])`.
- `variable "labels"` of type `map(string)`.
- a `terraform_data` whose `input` is `{ count = length(var.ports), labels = var.labels }`.
- outputs proving type conversions with `type()` isn't a function — instead use `jsonencode` to show structure.

Pass an invalid port and confirm validation fails.

## 6. Break/fix lab

**Fault:** pass a list where a `set(string)` is required for `for_each`: `for_each = ["a", "b"]`.

**Symptom:** `The given "for_each" argument value is unsuitable: the "for_each" argument must be a map, or set of strings, and you have provided a value of type tuple` (or similar).

**Diagnosis:** read the type error; confirm the argument type.

**Root cause:** `for_each` needs a `map` or `set(string)`, not a `list`/`tuple`.

**Fix:** wrap with `toset(["a","b"])` or build a `map`. Re-run `validate`/`plan`.

## 7. Plan reasoning

Prediction exercise:
- `toset` reorder → **no diff**.
- `count` list reorder → addresses shift (`[0]`,`[1]`) → resource churn.
- Changing a map key → destroy old address + create new.
Write each prediction, then confirm with `plan`. This is exactly why `for_each` with maps is preferred.

## 8. Production notes

- **Stable keys matter** — `for_each` over `map` prevents cascading re-creates during list edits.
- **Validate numeric ranges** (ports, sizes) to avoid provider errors mid-apply.
- **Use `object` types for module inputs** — they document and enforce the contract.
- Avoid `any` in module interfaces; it defeats validation and hides breaking changes.

## 9. Interview practice (answer aloud)

1. **Q:** When would you use a `set` over a `list`?
   **A:** When order is irrelevant and uniqueness matters — e.g., `for_each` keys. Sets dedupe and provide stable identity.
2. **Q:** Why does `for_each` reject a list?
   **A:** It needs stable keys (map or set of strings); list indices are positional and unstable.
3. **Q:** What do `try` and `can` do?
   **A:** `try` returns the first non-erroring expression (safe defaults); `can` converts an expression to a boolean "is it valid".
4. **Q:** Difference between `object` and `tuple`?
   **A:** `object` has named attributes (map-like, heterogeneous); `tuple` is positional with fixed types per position.
5. **Q (scenario):** Reordering a list forces re-creation of all resources. Fix?
   **A:** Move from `count` to `for_each` keyed by a stable string (name), converting the list to a map.

## 10. Exit criteria & self-assessment

- [ ] Used primitive, collection, structural types.
- [ ] Demonstrated set vs list ordering behavior.
- [ ] Converted list→map for stable `for_each`.
- [ ] Fixed a type-mismatch error.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 07](./day-07-outputs-and-locals.md) · Next: [Day 09 — Expressions](./day-09-expressions.md)
- Practical: [`../practicals/02-for-each-vs-count/`](../practicals/02-for-each-vs-count/)
