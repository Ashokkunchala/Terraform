# Day 10 — For Expressions

| Field | Value |
|---|---|
| **Day** | 10 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–09. |
| **Cost** | None. |
| **Working dir** | `practicals/02-for-each-vs-count` |

## 1. Learning objectives

By the end you can:
1. Transform collections with list `[for ...]` and map `{for ...}` comprehensions.
2. Filter with `if`, and group with `...` (grouping mode).
3. Combine `for` with functions like `merge`, `flatten`, and `distinct`.
4. Convert lists to keyed maps to drive stable `for_each`.

## 2. Concept

### List comprehension

```hcl
locals {
  names   = ["web", "api", "worker"]
  upper   = [for n in local.names : upper(n)]
  only_w  = [for n in local.names : n if startswith(n, "w")]   # filter
  indexed = [for i, n in local.names : "${i}-${n}"]            # with index
}
```

### Map comprehension (the key to stable `for_each`)

```hcl
locals {
  servers = [
    { name = "web",  port = 80 },
    { name = "api",  port = 8080 },
  ]

  by_name = { for s in local.servers : s.name => s }   # map keyed by name
  ports   = { for s in local.servers : s.name => s.port }
}
```

`local.by_name` gives stable keys → use `for_each = local.by_name`. Editing the list (adding/removing an element) only affects that key, not every index.

### Grouping mode (`...`)

```hcl
locals {
  items = [
    { env = "dev",  name = "a" },
    { env = "prod", name = "b" },
    { env = "prod", name = "c" },
  ]

  by_env = { for i in local.items : i.env => i.name... }
  # { dev = ["a"], prod = ["b","c"] }
}
```

Grouping collects matching values into a list per key.

### Common transformations

```hcl
locals {
  ids       = [for s in aws_instance.web : s.id]
  flat      = flatten([[1,2],[3,4]])          # [1,2,3,4]
  uniq      = distinct(["a","a","b"])          # ["a","b"]
  merged    = merge([for m in var.maps : m]...) # spread with ...
  value_map = { for k, v in var.tags : k => upper(v) }
}
```

### Common misconceptions

- **"`for` is a loop that mutates."** It's an expression that produces a new collection; it never mutates input.
- **"`[...]` always yields a list."** `{...}` yields a map/object; choose based on whether you need keys.
- **"Duplicate keys are allowed silently."** In map comprehension the last duplicate wins — a data-loss trap; use keys you know are unique.

## 3. Hands-on build

```bash
cd practicals/02-for-each-vs-count
terraform init -backend=false
terraform validate
terraform plan
```

Add:

```hcl
variable "users" {
  type    = list(string)
  default = ["alice", "bob", "carol"]
}

locals {
  user_map = { for u in var.users : u => upper(u) }
}

resource "terraform_data" "users" {
  for_each = local.user_map
  input    = { name = each.key, display = each.value }
}

output "keys" {
  value = sort(keys(terraform_data.users))
}
```

**Predict:** three `terraform_data.users["alice|bob|carol"]` creates with stable keys. Remove `"bob"` and confirm only bob is destroyed.

## 4. Real-time task

**Task:** Build a name→CIDR map from a list of AZs.
1. `variable "azs"` list of 3 AZs.
2. `locals.private_subnets = { for i, az in var.azs : az => cidrsubnet("10.0.0.0/16", 8, i) }`.
3. Use `for_each = local.private_subnets` on a `terraform_data` (representing a subnet).

Acceptance: map keys are AZ names (stable), values are valid CIDRs; reordering AZs doesn't churn resources because keys are AZs.

## 5. Mini-project

`practicals/12-for-expressions/main.tf`:
- Given `local.services = [{name="web",tier="front"}, {name="api",tier="back"}, {name="cache",tier="back"}]`.
- Compute `front_names` (filter), `by_tier` (grouping `...`), and `name_to_tier` (map).
- Drive a `for_each` from `name_to_tier`.

Verify with `terraform output -json` and confirm grouping returns lists.

## 6. Break/fix lab

**Fault:** map comprehension with duplicate keys: `{ for s in [ {k="a"}, {k="a"} ] : s.k => s }`.

**Symptom:** no error, but only **one** key `a` survives — silent data loss (last wins).

**Diagnosis:** inspect the output length; compare input count.

**Root cause:** non-unique map keys collapse.

**Fix:** use a guaranteed-unique key (e.g., include index `s.id` or a composite), or switch to grouping `...` if you need all values.

## 7. Plan reasoning

Predict:
- `list → map` with unique keys: one resource per key.
- Removing an item: only that key's resource destroyed.
- Renaming a key: destroy old + create new (key identity change).
Write predictions, then run `plan` and confirm.

## 8. Production notes

- **Always key `for_each` maps by something stable and unique** (name/id), never by index.
- **Watch duplicate keys** — they silently collapse and cause missing infrastructure.
- Large comprehensions over API results can be slow/expensive; consider data-source filtering.
- Review comprehension outputs with `terraform console` before wiring them into resources.

## 9. Interview practice (answer aloud)

1. **Q:** How do you convert a list of objects to a map for `for_each`?
   **A:** `{ for o in list : o.name => o }` — keys become stable identifiers.
2. **Q:** What does the `...` grouping modifier do?
   **A:** It collects all values for each key into a list instead of overwriting duplicates.
3. **Q:** Why is a `for` expression not a loop?
   **A:** It's a pure expression producing a new collection; it doesn't mutate or execute side effects.
4. **Q:** What happens with duplicate keys in a map comprehension?
   **A:** The last value wins and earlier ones are dropped — silent data loss.
5. **Q (scenario):** A list of subnets used with `count` churns on reorder. Redesign?
   **A:** Build `{ for s in subnets : s.name => s }` and use `for_each`; keys are names, so reordering has no effect.

## 10. Exit criteria & self-assessment

- [ ] Wrote list and map comprehensions.
- [ ] Filtered and grouped collections.
- [ ] Drove `for_each` from a stable map.
- [ ] Diagnosed duplicate-key collapse.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 09](./day-09-expressions.md) · Next: [Day 11 — Meta-Arguments](./day-11-meta-arguments.md)
- Practical: [`../practicals/02-for-each-vs-count/`](../practicals/02-for-each-vs-count/)
