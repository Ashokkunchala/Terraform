# Day 07 — Outputs and Locals

| Field | Value |
|---|---|
| **Day** | 07 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–06. |
| **Cost** | None. |
| **Working dir** | `practicals/01-variables-locals-outputs` |

## 1. Learning objectives

By the end you can:
1. Use `outputs` as the stable contract of a module and read them via `terraform output`.
2. Use `locals` to compute values once and avoid duplication.
3. Explain when to use a local vs a variable vs an output.
4. Mark sensitive outputs and explain the state implications.

## 2. Concept

### Locals — computed, internal values

```hcl
locals {
  name_prefix = "${var.project}-${var.environment}"
  default_tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "Terraform"
    Owner       = var.owner
  }
  tags = merge(local.default_tags, var.extra_tags)
}
```

- Locals are **not inputs and not outputs** — they are internal derived values with names.
- Use them to avoid repeating an expression and to give semantics to a computation (`local.name_prefix` reads better than a 40-char interpolation everywhere).
- Locals can reference other locals, variables, resources, and data sources.

### Outputs — the module contract

```hcl
output "name_prefix" {
  description = "Computed name prefix."
  value       = local.name_prefix
}

output "db_password" {
  value     = aws_db_instance.main.password
  sensitive = true
}
```

- Outputs expose values to the CLI (`terraform output`), to parent modules (`module.x.name_prefix`), and to remote state consumers.
- `description` documents the contract; treat outputs like a public API — changing/removing one is a breaking change for callers.

### Variable vs local vs output

| | Purpose | Set by | Visible where |
|---|---|---|---|
| variable | input | caller / tfvars | inside module |
| local | derived helper | config author | inside module |
| output | result / contract | computed | caller / CLI |

Misconception: **"locals are like variables I can override."** No — locals are computed; they cannot be passed in. If a value must be caller-controlled, it's a variable.

### Sensitive outputs (misconception)

`sensitive = true` redacts the value in `terraform output` and plan. It does **not** remove it from state. `terraform output -raw` for a sensitive value is blocked unless you add `-show-sensitive` (Terraform 1.10+ has `-show-sensitive`). The safer pattern is to store secrets in Secrets Manager and output only the ARN/name.

## 3. Hands-on build

```bash
cd practicals/01-variables-locals-outputs
terraform init -backend=false
terraform validate
terraform apply -auto-approve
terraform output
terraform output -json
terraform output -raw name_prefix
terraform destroy -auto-approve
```

**Predict:** three outputs (`name_prefix`, `tags`, `resource_id`); `resource_id` is known only after apply.

Add:

```hcl
output "tag_keys" {
  value = sort(keys(local.tags))
}

output "secret_example" {
  value     = var.owner
  sensitive = true
}
```

Re-run `apply`; observe `secret_example` shows `(sensitive value)` in plan/output.

## 4. Real-time task

**Task:** Consume an output across modules (preview of Day 20).
1. In `practicals/04-mini-module/`, call the `greeter` module and capture `module.greeter.greeting` in a root output.
2. Run `terraform output greeting`.
3. Change the module's internal variable and confirm the output flows through without changing the root's reference.

Acceptance: you can show the root output deriving from a child module output, and explain the contract layering.

## 5. Mini-project

Build `practicals/09-outputs-locals/main.tf` that:
- computes `local.names` from a `for` (3 names),
- exposes an output map `name_by_upper = { for n in local.names : n => upper(n) }`,
- exposes a `sensitive` output for a fake token from a variable,
- exposes `summary` as `jsonencode`.

Run `apply` and `terraform output -json | ConvertFrom-Json` (PowerShell) to prove consumers get structured data.

## 6. Break/fix lab

**Fault:** reference an output that doesn't exist: `terraform output missing_output`.

**Symptom:** `Output "missing_output" not found` with available output names listed.

**Diagnosis:** run `terraform output` (no name) to list outputs; check spelling/case.

**Root cause:** name mismatch or the output is defined in a different module/root.

**Fix:** correct the name or add the output; re-run `apply` so state/outputs refresh.

## 7. Plan reasoning

Changing a local that feeds only an output: predict **output-only change** (`Changes to Outputs:`), no resource diff. Changing a local that feeds a resource argument: predict an in-place `~` or replacement depending on the argument. This distinction shows you understand locals are just derived values, not resources.

## 8. Production notes

- **Outputs are an API** — deprecate gradually; don't silently remove.
- **Never output raw secrets**; output secret ARNs instead. Sensitive outputs are still in state — encrypt and restrict state.
- **Use locals to standardize tags/names** so every resource in a module is consistent.
- Cross-stack consumption via `terraform_remote_state` (Day 55) should read only stable, non-sensitive outputs.

## 9. Interview practice (answer aloud)

1. **Q:** Difference between a local and a variable?
   **A:** A variable is a caller-provided input; a local is an internal computed value. Locals can't be set from outside.
2. **Q:** Why are outputs described as a contract?
   **A:** Parent modules and remote consumers depend on output names/types; changing them breaks callers like an API change.
3. **Q:** Does `sensitive = true` protect a secret fully?
   **A:** No — it redacts CLI output; the value stays in state. Protect state and prefer secret managers.
4. **Q:** When should you NOT use an output?
   **A:** For internal-only values; use a local instead. Outputs should be intentional cross-boundary results.
5. **Q (scenario):** A downstream stack reads `data.terraform_remote_state` and breaks after a refactor. Cause?
   **A:** An output name/type changed or was removed — a breaking contract change. Restore/deprecate-rename and coordinate releases.

## 10. Exit criteria & self-assessment

- [ ] Used locals and outputs deliberately.
- [ ] Read outputs via CLI (raw/json).
- [ ] Marked a sensitive output and explained state implications.
- [ ] Consumed a module output from a root.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 06](./day-06-variables.md) · Next: [Day 08 — Types](./day-08-types.md)
- Practical: [`../practicals/01-variables-locals-outputs/`](../practicals/01-variables-locals-outputs/)
