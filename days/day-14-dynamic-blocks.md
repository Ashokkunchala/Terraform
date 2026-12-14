# Day 14 — Dynamic Blocks

| Field | Value |
|---|---|
| **Day** | 14 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–13. |
| **Cost** | None. |
| **Working dir** | `practicals/03-conditions-and-dynamic` |

## 1. Learning objectives

By the end you can:
1. Generate repeated nested blocks with `dynamic`.
2. Use `iterator`, `content`, and nested `dynamic` blocks.
3. Know when **not** to use `dynamic` (readability/cost).
4. Debug the common "dynamic block hides a validation error" failure.

## 2. Concept

### Why dynamic blocks exist

Some resources require repeated **nested blocks**, e.g. a security group with many `ingress` blocks:

```hcl
resource "aws_security_group" "app" {
  name = "app"

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }
}
```

With many rules this is verbose. `dynamic` generates the blocks from a collection:

```hcl
variable "ingress_rules" {
  type = list(object({
    from_port   = number
    to_port     = number
    protocol    = string
    cidr_blocks = list(string)
  }))
  default = [
    { from_port = 80,  to_port = 80,  protocol = "tcp", cidr_blocks = ["10.0.0.0/16"] },
    { from_port = 443, to_port = 443, protocol = "tcp", cidr_blocks = ["10.0.0.0/16"] },
  ]
}

resource "aws_security_group" "app" {
  name = "app"

  dynamic "ingress" {
    for_each = var.ingress_rules
    content {
      from_port   = ingress.value.from_port
      to_port     = ingress.value.to_port
      protocol    = ingress.value.protocol
      cidr_blocks = ingress.value.cidr_blocks
    }
  }
}
```

### iterator (rename the loop variable)

```hcl
dynamic "ingress" {
  for_each = var.ingress_rules
  iterator = rule
  content {
    from_port = rule.value.from_port
  }
}
```

Default iterator name = the block label (`ingress`). Rename when nesting to avoid confusion.

### Nested dynamic blocks

```hcl
dynamic "ingress" {
  for_each = var.rules
  content {
    from_port = ingress.value.port
    dynamic "security_groups" {
      for_each = ingress.value.sg_ids
      content {
        security_groups = security_groups.value
      }
    }
  }
}
```

### When NOT to use dynamic (important)

- If the block appears **once or twice**, write it literally — reviewers can read it.
- `dynamic` hides values, defeats `terraform validate`'s ability to check literal block arguments in some cases, and produces confusing plans.
- Prefer purpose-built modules (e.g., `terraform-aws-modules/security-group`) that expose a clean variable interface over `dynamic` in every adopter.

### Common misconceptions

- **"`dynamic` is a loop that runs code."** It generates blocks from a collection; there are no side effects.
- **"You can `dynamic` top-level arguments."** No — only nested **blocks**.
- **"dynamic always improves readability."** Often the opposite; use it for *data-driven repetition*, not to be clever.

## 3. Hands-on build

```bash
cd practicals/03-conditions-and-dynamic
terraform init -backend=false
terraform validate
terraform plan
```

Study the existing `dynamic` block. Then convert a static two-block example into a `dynamic` one and compare the plan output — the generated blocks look identical to handwritten ones.

Add a third rule to `var.ingress_rules` and predict: one more nested block in the resource, no replacement (in-place `~` if the SG supports in-place rule changes; in practice SGs are often recreated by provider depending on the specific block — for learning, note the plan symbol).

## 4. Real-time task

**Task:** Drive security group rules from a variable map.
1. Define `var.rules` as `map(object({port=number, cidrs=list(string)}))`.
2. `dynamic "ingress" { for_each = var.rules ... }`.
3. Add a rule by adding a map key; confirm it appears as a new block.

Acceptance: adding/removing a map key changes only that rule block; the plan is readable and matches intent.

## 5. Mini-project

`practicals/15-dynamic-blocks/main.tf` (cloud-free): use a built-in resource that accepts nested blocks. `terraform_data` doesn't, so model it with a `check`/`locals` demonstration instead:
- Build `local.generated = flatten([for k, r in var.rules : [for c in r.cidrs : { key = k, cidr = c, port = r.port }]])` — this shows the expansion `dynamic` would produce.
- Output the expanded list to prove the mapping.

This teaches the mental model of `dynamic` without needing a cloud resource. (Optional AWS variant: SG with `dynamic ingress` in a sandbox.)

## 6. Break/fix lab

**Fault:** reference `ingress.value.port` but the variable objects use key `from_port`.

**Symptom:** `Unsupported attribute` / `This object does not have an attribute named "port"`.

**Diagnosis:** the error names the missing attribute; check the variable `type` object fields.

**Root cause:** attribute name mismatch between the object type and `content`.

**Fix:** align names (`ingress.value.from_port`) or update the type. Re-validate.

## 7. Plan reasoning

Predict: increasing the collection adds nested blocks; the container resource may show `~` (in-place) or `-/+` (replacement) depending on whether the provider supports in-place nested-block updates. For SGs, AWS provider often re-creates on certain rule changes — always read the plan symbol, never assume in-place.

## 8. Production notes

- Prefer **well-designed modules** with simple list/map variables over `dynamic` in every consumer.
- Validate the input collection with a `validation` block so bad rules fail at plan time, not apply.
- Overusing `dynamic` makes security reviews harder — reviewers can't see concrete rules at a glance.
- Some providers require replacement when nested blocks change; call out the cost/blast radius in review.

## 9. Interview practice (answer aloud)

1. **Q:** What problem does `dynamic` solve?
   **A:** Generating repeated nested blocks from a collection, avoiding copy-paste for data-driven config.
2. **Q:** How do you rename the loop variable?
   **A:** `iterator = name`, then reference `name.value`/`name.key`.
3. **Q:** When should you avoid `dynamic`?
   **A:** For one or two static blocks; literal blocks are clearer and more reviewable. Prefer module interfaces for reuse.
4. **Q:** Can `dynamic` create top-level arguments?
   **A:** No — only nested blocks within a resource/data/module block.
5. **Q (scenario):** A plan is unreadable because everything is `dynamic`. What do you do?
   **A:** Refactor to a purpose-built module with explicit variables, or use literal blocks for the small fixed set; reserve `dynamic` for genuinely variable repetition.

## 10. Exit criteria & self-assessment

- [ ] Converted static nested blocks to `dynamic`.
- [ ] Used `iterator` and nested dynamic.
- [ ] Explained when not to use dynamic.
- [ ] Fixed an attribute-name mismatch.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 13](./day-13-data-sources.md) · Next: [Day 15 — Dependency Graph](./day-15-dependency-graph.md)
- Practical: [`../practicals/03-conditions-and-dynamic/`](../practicals/03-conditions-and-dynamic/)
