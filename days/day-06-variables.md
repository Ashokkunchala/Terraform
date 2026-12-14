# Day 06 — Variables

| Field | Value |
|---|---|
| **Day** | 06 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–05. |
| **Cost** | None. |
| **Working dir** | `practicals/01-variables-locals-outputs` |

## 1. Learning objectives

By the end you can:
1. Declare input variables with `type`, `description`, `default`, and `validation`.
2. Explain variable precedence and the `tfvars` loading order.
3. Use `sensitive`, `nullable`, and complex variable types correctly.
4. Avoid the common anti-patterns (untyped vars, secrets in tfvars committed to git).

## 2. Concept

### Anatomy

```hcl
variable "environment" {
  type        = string
  description = "Deployment environment."
  default     = "dev"
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod."
  }
}
```

- `type` — string/number/bool, or `list(T)`, `set(T)`, `map(T)`, `object({...})`, `tuple([...])`, `any`.
- `description` — shown in docs/`terraform-docs`; write it for reviewers.
- `default` — makes the variable optional; without one it is required.
- `validation` — runs at plan time; fail fast with a clear message.
- `sensitive = true` — redacts the value in CLI output and plan (but it is still in state!).
- `nullable = false` — rejects an explicit `null`.

### Variable precedence (highest wins)

1. `-var` and `-var-file` on the CLI (last one wins if repeated).
2. `*.auto.tfvars` and `*.auto.tfvars.json` (lexical order).
3. `terraform.tfvars` / `terraform.tfvars.json`.
4. `TF_VAR_<name>` environment variables.
5. `default` in the variable block.

### Common misconceptions

- **"Lots of variables = good design."** No. Variables are the *public API* of a module. Too many required variables make modules hard to use; prefer sensible defaults and locals for internals.
- **"`sensitive = true` hides it from state."** False. It redacts CLI output only; the value is still stored in state. Protect state (Day 17).
- **"Secrets in `terraform.tfvars` are safe if gitignored."** Fragile. Use a secret manager or CI-provided env, not a file that can be force-added.

### Complex types example

```hcl
variable "instances" {
  type = map(object({
    instance_type = string
    count         = number
  }))
  default = {
    web = { instance_type = "t3.micro", count = 2 }
    api = { instance_type = "t3.small", count = 1 }
  }
}
```

Map keys become stable identifiers in `for_each` (Day 11), which avoids index-shift replacement.

## 3. Hands-on build

Open `practicals/01-variables-locals-outputs/main.tf`. It declares `project`, `environment`, `owner`, `extra_tags`, all typed with validation on two.

Run and experiment:

```bash
cd practicals/01-variables-locals-outputs
terraform init -backend=false
terraform validate
terraform plan -var="project=payments" -var="environment=prod"
terraform plan -var-file=terraform.tfvars.example   # if you create values from it
```

Create a local `dev.auto.tfvars` (gitignored is `*.tfvars`, but auto files are also `*.tfvars` → ignored) with:

```hcl
project = "shop"
```

and confirm it loads automatically.

**Predict:** providing `-var` `project` overrides the auto file; validation still rejects an invalid env.

## 4. Real-time task

**Task:** Prove precedence. Set `project` in **four** places and observe which wins:
1. `default = "demo"` in the variable block.
2. `$env:TF_VAR_project = "from-env"`.
3. `dev.auto.tfvars` with `project = "from-auto"`.
4. CLI `-var="project=from-cli"`.

Run `terraform plan` for each combination and record the winning value. Expected final precedence: CLI > auto > env > default. (Note: `TF_VAR_` sits above `default` but below tfvars files.)

Acceptance: a table of which value won at each step, matching the documented precedence.

## 5. Mini-project

Extend the practical with a validated complex variable:

```hcl
variable "services" {
  type = map(object({
    replicas = number
    cpu      = number
  }))
  default = {}

  validation {
    condition     = alltrue([for s in values(var.services) : s.replicas >= 1 && s.cpu > 0])
    error_message = "Each service needs replicas >= 1 and cpu > 0."
  }
}
```

Pass a valid map via `-var-file`, then pass an invalid one and confirm the validation error. Document the error text in your log.

## 6. Break/fix lab

**Fault:** pass `-var="environment=production"` (not in the allowed list).

**Symptom:** `Invalid value for variable "environment"` with your `error_message`.

**Diagnosis:** read the validation message; confirm the allowed set in the variable block.

**Root cause:** value violates the `contains([...])` condition.

**Fix:** use `prod` (the allowed value) or extend the allowed set intentionally — and update consumers/cost tagging accordingly.

## 7. Plan reasoning

If you change only `project`, predict: `terraform_data.input` updates in place (`~`), outputs change, **no** replacement. If `project` feeds an immutable resource name later (e.g., a bucket that must be unique/immutable), changing it may force replacement — that is the risk of over-using variables for names that should be stable.

## 8. Production notes

- **Validate inputs** — catch bad values at plan time, not mid-apply.
- **Don't expose secrets via variables** where a secret manager fits; avoid committing `*.tfvars` with real values.
- **Use stable, minimal public APIs** for root modules; too many knobs = fragile.
- **Tagging variables** (`environment`, `owner`) should drive `default_tags` (Day 04).

## 9. Interview practice (answer aloud)

1. **Q:** What's the variable precedence order?
   **A:** CLI `-var`/`-var-file` > `*.auto.tfvars` > `terraform.tfvars` > `TF_VAR_` env > `default`.
2. **Q:** Does `sensitive = true` keep a value out of state?
   **A:** No — it only redacts CLI output. The value remains in state, so state must be protected.
3. **Q:** Why add `validation` blocks?
   **A:** Fail fast at plan time with a clear message instead of creating bad infrastructure or failing mid-apply.
4. **Q:** When is a variable without a default a bad idea in a reusable module?
   **A:** When it forces every caller to pass a value that has an obvious safe default; erodes usability. Provide defaults or use locals.
5. **Q (scenario):** A required variable causes CI to hang. Why?
   **A:** Missing value and no `-input=false`; Terraform waits for interactive input. Provide the value via `-var`/`-var-file`/env and set `-input=false`.

## 10. Exit criteria & self-assessment

- [ ] Wrote typed variables with validation.
- [ ] Demonstrated precedence with a table.
- [ ] Used a complex map/object type.
- [ ] Explained the `sensitive` limitation.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 05](./day-05-resources.md) · Next: [Day 07 — Outputs and Locals](./day-07-outputs-and-locals.md)
- Practical: [`../practicals/01-variables-locals-outputs/`](../practicals/01-variables-locals-outputs/)
