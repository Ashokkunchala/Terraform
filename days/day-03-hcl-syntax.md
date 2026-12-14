# Day 03 — HCL Syntax

| Field | Value |
|---|---|
| **Day** | 03 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–02. |
| **Cost** | None. |
| **Working dir** | `practicals/01-variables-locals-outputs` |

## 1. Learning objectives

By the end you can:
1. Write valid HCL: blocks, arguments, expressions, comments, and string templates.
2. Explain the difference between arguments and blocks, and between a block *type* and *labels*.
3. Use `terraform fmt` to normalize style and understand why style matters for review.
4. Split a configuration across `.tf`, `.tfvars`, and `.tf.json` files and explain the load rules.

## 2. Concept

### HCL structure

HCL is built from **blocks** and **arguments**:

```hcl
<block_type> "<label1>" "<label2>" {
  argument_name = <expression>
  nested_block {
    argument = <expression>
  }
}
```

Example — a resource has **two labels** (type and name):

```hcl
resource "aws_s3_bucket" "logs" {   # block type=resource, labels=aws_s3_bucket, logs
  bucket = "myapp-logs"             # argument
  tags = {                          # argument with object value
    Environment = "prod"
  }
}
```

A resource's address is `aws_s3_bucket.logs` — type + name. That address is its identity in state.

### Arguments vs blocks (misconception #1)

- **Argument** = `key = value`.
- **Block** = `key { ... }` (can repeat). You cannot write `= ` before a block.

This trips people coming from JSON/YAML: `tags = {...}` is an argument; `ingress { ... }` is a block.

### Expressions and string templates

```hcl
locals {
  region  = "us-east-1"
  name    = "${var.project}-${var.environment}"           # interpolation
  literal = "$${not_interpolated}"                         # escape a ${
  count_n = "%{ if var.enabled }on%{ else }off%{ endif }"  # template directive
  upper_n = upper(local.name)
}
```

- `"${expr}"` interpolates.
- `"$${...}"` escapes, producing a literal `${...}`.
- Heredocs use `<<EOT ... EOT` (and `<<-EOT` to trim leading indentation).

### Comments

```hcl
# line comment
// also a line comment
/* block
   comment */
```

### File loading rules

- Terraform loads **all** `*.tf` and `*.tf.json` files in the working directory as one module.
- **Load order is lexical but irrelevant** — again, dependencies (references) drive order, not filenames.
- `terraform.tfvars` and `*.auto.tfvars` are auto-loaded for variable values; other `.tfvars` need `-var-file`.
- `.terraform.lock.hcl` records provider selections — commit it.
- `.terraform/` is the working dir — never commit.

### Common misconceptions

- **"Semicolons are required."** No — HCL does not use them; `terraform fmt` enforces newline style.
- **"Order in files matters."** No — only references matter.
- **"`.tf` vs `.tfvars` are interchangeable."** No — `.tf` is config, `.tfvars` only supplies variable values.

## 3. Hands-on build

Open `practicals/01-variables-locals-outputs/main.tf`. Study how a variable has `type`, `description`, `default`, and a `validation` block nested inside it:

```hcl
variable "project" {
  type        = string
  description = "Project name used in naming."
  default     = "demo"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.project))
    error_message = "project must start with a lowercase letter and contain only a-z, 0-9, hyphen (2-21 chars)."
  }
}
```

Run:

```bash
cd practicals/01-variables-locals-outputs
terraform fmt -recursive
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** the plan shows two outputs (`name_prefix`, `tags`) and one `terraform_data` resource to create. No provider/cloud calls.

Add a heredoc output to `main.tf` and re-run:

```hcl
output "summary" {
  value = <<-EOT
    project=${var.project}
    environment=${var.environment}
    tags=${jsonencode(local.tags)}
  EOT
}
```

Confirm `terraform fmt` keeps `<<-EOT` aligned and `plan`/`apply` render it.

## 4. Real-time task

**Task:** Create a `defaults.auto.tfvars` in the practical folder to override values without editing code:

```hcl
project     = "payments"
environment = "prod"
owner       = "platform"
```

Run `terraform plan` and confirm values change. Then create `prod.tfvars` with different values and run `terraform plan -var-file=prod.tfvars` — observe that `*.auto.tfvars` still loads first and `-var-file` values win over auto-loaded ones per precedence.

Acceptance: you can state the precedence order: `-var` > `-var-file`/auto.tfvars > `default`.

## 5. Mini-project

Create `practicals/06-hcl-syntax/main.tf` demonstrating every construct:
- a variable with validation,
- a local using a template directive,
- a resource with a nested block (use `terraform_data` and a `provisioner "local-exec"` that only echoes, or a `check` block),
- an output using `jsonencode`.

Requirements: `terraform fmt -check` passes, `validate` passes, `plan` runs. Commit only the `.tf` files (no state).

## 6. Break/fix lab

**Fault:** write `tags = { Environment = "prod"` (drop the closing brace) and a nested `ingress = { ... }` written as an argument where a block is required.

**Symptom:** `terraform validate` reports `Missing attribute separator` / `Unsupported block type` with a line pointer.

**Diagnosis:** read the caret (`^`) and line number; HCL errors point at the exact character.

**Root cause:** unbalanced braces and using `=` on a block.

**Fix:** close the brace; convert the nested block to `block_name { ... }` without `=`; run `terraform fmt` then `validate`.

## 7. Plan reasoning

After adding the heredoc output, predict: outputs go from 2 to 3; no resource changes; the `terraform_data` stays the same. Run `plan` and confirm no `~`/`-`/`+` on the resource (only output changes). This trains the "output-only change" pattern you'll see constantly.

## 8. Production notes

- Keep files small and purpose-named (`network.tf`, `iam.tf`, `outputs.tf`) so reviews are readable.
- Commit `.terraform.lock.hcl`; never commit `.terraform/`, state, or `.tfvars` with secrets.
- Prefer `terraform fmt` in a pre-commit hook / CI so style never blocks review.
- Hidden template logic (`%{ if }`) can be hard to review — keep expressions simple and documented.

## 9. Interview practice (answer aloud)

1. **Q:** What's the difference between an argument and a block?
   **A:** Argument is `key = value`; a block is `key { ... }` and can repeat. A block cannot use `=`.
2. **Q:** How does Terraform decide file load order?
   **A:** It loads all `.tf`/`.tf.json` files in the directory; order is irrelevant because the dependency graph drives execution.
3. **Q:** What is `terraform.tfvars` versus a `.tf` file?
   **A:** `.tf` contains configuration; `.tfvars` only supplies variable values and is auto-loaded when named `terraform.tfvars`/`*.auto.tfvars`.
4. **Q:** How do you escape `${` in a string?
   **A:** Use `$${` to emit a literal `${`.
5. **Q (scenario):** A teammate's `plan` includes resources from a file they thought was disabled. Why?
   **A:** All `.tf` files in the directory load together. To disable config you must remove/rename it or guard with `count`/`for_each`; renaming to something not ending in `.tf` is one option.

## 10. Exit criteria & self-assessment

- [ ] Wrote and formatted valid HCL with blocks/arguments.
- [ ] Used templates and a heredoc.
- [ ] Explained file loading and tfvars precedence.
- [ ] Fixed the syntax fault from the error pointer.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 02](./day-02-cli-workflow.md) · Next: [Day 04 — Providers](./day-04-providers.md)
- Practical: [`../practicals/01-variables-locals-outputs/`](../practicals/01-variables-locals-outputs/)
