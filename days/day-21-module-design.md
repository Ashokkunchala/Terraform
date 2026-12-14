# Day 21 — Module Design

| Field | Value |
|---|---|
| **Day** | 21 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Day 20. |
| **Cost** | None. |
| **Working dir** | `practicals/04-mini-module`, `modules/tags` |

## 1. Learning objectives

By the end you can:
1. Design a module contract: minimal required inputs, sensible defaults, stable outputs.
2. Use `optional()` object attributes for forward-compatible interfaces.
3. Decide module granularity (one resource vs a cohesive platform).
4. Write a module README + example that a teammate can use without reading internals.

## 2. Concept

### The module contract

A good module is like a function with a clear signature:
- **Inputs** = parameters. Minimal required, sensible defaults, validated.
- **Outputs** = return values. Only what callers need, documented, stable.
- **Internals** = hidden. Resources, locals, naming conventions.

### Designing inputs

```hcl
variable "name" {
  type        = string
  description = "Base name for all resources."
  validation {
    condition     = can(regex("^[a-z0-9-]{2,32}$", var.name))
    error_message = "name must be 2-32 lowercase alphanumerics or hyphens."
  }
}

variable "environment" {
  type        = string
  description = "Deployment environment."
  default     = "dev"
}

variable "tags" {
  type        = map(string)
  description = "Extra tags merged over defaults."
  default     = {}
}
```

Principles:
- **Few required inputs.** Only things that must differ per call.
- **Defaults for the 80% case.**
- **Validate** to fail fast.
- **Pass-through `tags` map** merged over module defaults (see `modules/tags`).

### `optional()` for forward-compatible objects

```hcl
variable "config" {
  type = object({
    instance_type = optional(string, "t3.micro")
    multi_az      = optional(bool, false)
    backup_days   = optional(number, 7)
  })
  default = {}
}
```

`optional(type, default)` (Terraform ≥ 1.3) lets callers set only what they need without breaking when you add attributes later.

### Module granularity

| Too fine | Too coarse | Just right |
|---|---|---|
| one module per resource | one module for the whole app + network + DB | one cohesive capability (network, service, database) |
| callers glue everything | hard to reuse/test/change | composable, testable, clear contract |

Aim for **cohesive, single-capability** modules (e.g., "an S3 website", "an ECS service") that compose into platforms.

### Outputs design

```hcl
output "id" {
  description = "Resource identifier."
  value       = aws_s3_bucket.this.id
}
output "arn" {
  description = "Resource ARN."
  value       = aws_s3_bucket.this.arn
}
```

- Output **identifiers others need** (id, arn, endpoint, name).
- Don't dump every attribute; keep the contract small and stable.
- Never output secrets.

### Common misconceptions

- **"More variables = more flexible = better."** No — an exploding input surface is hard to use and maintain. Prefer defaults + `object` types.
- **"Module should hardcode tags."** No — accept a `tags` map and merge over defaults.
- **"Outputs are free to change."** No — outputs are an API; changes break callers.

## 3. Hands-on build

Study `modules/tags` as a reference contract:
- Inputs: `project`, `environment`, `owner` (required), `extra` (map, default `{}`).
- Output: `tags` (merged map).
- It does only one thing → highly reusable.

Now improve `practicals/04-mini-module/modules/greeter/`:
- Add a `config` object with `optional()` fields (e.g., `prefix`, `uppercase`).
- Add validation for a name input.
- Add a clear `README.md` with inputs/outputs table and a usage example.

```bash
cd practicals/04-mini-module
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** after adding a required-with-default `optional` object, existing callers still work (defaults fill in). Only callers that pass an invalid value fail validation.

## 4. Real-time task

**Task:** Harden a module interface.
1. Add `optional(string, ...)`/`optional(bool, ...)` to a config object.
2. Add a `validation` on a name.
3. Add `tags` pass-through merged over defaults.
4. Verify an old caller (no new fields) still plans cleanly.

Acceptance: the module is backward compatible; invalid input fails at plan time with your message.

## 5. Mini-project

Create `practicals/22-module-design/modules/service/`:
- Inputs: `name` (validated), `environment` (default dev), `config` object with optional fields, `tags` map.
- Outputs: `name`, `id` (from a `terraform_data`), `tags` (merged).
- README with a `terraform-docs`-style table and a usage block.
- Call it from the root with two configurations (dev/prod) showing defaults vs overrides.

Deliverable: `fmt -check`, `validate`, `plan` clean; README accurate.

## 6. Break/fix lab

**Fault:** add a **new required** input to a module already used by a caller without updating that caller.

**Symptom:** `Missing required argument` naming the variable and module call.

**Diagnosis:** the error points at the module block; read which input is missing.

**Root cause:** breaking change — new required variable without a default.

**Fix:** give the new variable a safe `default` (backward-compatible) or update all callers. This is why `optional()`/defaults matter.

## 7. Plan reasoning

Predict: adding optional fields with defaults → **no changes** for existing callers. Adding a required field without default → validation error at plan, not a resource diff. Changing an output name → caller references break at plan/validate (contract change). Write and verify the first two.

## 8. Production notes

- **Backward compatibility** — add optional/defaulted inputs; never remove/rename outputs without a deprecation path.
- **Validation everywhere** — names, CIDRs, enums; fail at plan.
- **Tags pass-through** so org tagging standards apply (Day 04 `default_tags` + module merge).
- **Examples and tests** — a module without a runnable example is hard to trust; add a `terraform test` (Day 42).

## 9. Interview practice (answer aloud)

1. **Q:** How do you design a good module input surface?
   **A:** Minimal required inputs, sensible defaults, validation, and an `object` type with `optional()` fields for extensibility.
2. **Q:** What does `optional(type, default)` solve?
   **A:** Forward-compatible object inputs — callers set only what they need, and adding attributes later doesn't break them.
3. **Q:** How fine-grained should modules be?
   **A:** One cohesive capability per module — reusable and testable without becoming a monolith.
4. **Q:** How do you evolve outputs without breaking callers?
   **A:** Keep them stable, add new ones, deprecate old ones with notice; never silently rename/remove.
5. **Q (scenario):** Adding a required variable breaks 20 callers in CI. Prevent it?
   **A:** Make new inputs optional with defaults (backward compatible), and add `terraform test`/validation so breaking changes are caught in review.

## 10. Exit criteria & self-assessment

- [ ] Designed validated, defaulted inputs.
- [ ] Used `optional()` object attributes.
- [ ] Kept outputs minimal and stable.
- [ ] Wrote a module README with a usage example.
- [ ] Demonstrated backward compatibility.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 20](./day-20-modules-fundamentals.md) · Next: [Day 22 — Module Versioning](./day-22-module-versioning.md)
- Module example: [`../modules/tags/`](../modules/tags/)
