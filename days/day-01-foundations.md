# Day 01 — Terraform Foundations (IaC & the Core Workflow)

| Field | Value |
|---|---|
| **Day** | 01 / 60 |
| **Level** | L0 — Setup & safe workflow |
| **Time** | 60–90 min |
| **Prerequisites** | Terraform CLI installed (`terraform version`), Git, a text editor. No cloud account needed today. |
| **Cost** | None — this lesson uses the cloud-free lab `labs/00-local-basics`. |
| **Working dir** | `labs/00-local-basics` |

## 1. Learning objectives

By the end you can:
1. Explain what Infrastructure as Code (IaC) is and why Terraform is *declarative* rather than procedural.
2. Describe Terraform's architecture (core, providers, state) and the `init → fmt → validate → plan → apply → destroy` lifecycle.
3. Explain what "state" is and why it must never be committed.
4. Run the full local lifecycle on a cloud-free module and read the plan symbols.

## 2. Concept

### What is Terraform?

Terraform is a **declarative** Infrastructure-as-Code tool. You describe the *desired end state* of your infrastructure in HCL (HashiCorp Configuration Language). Terraform:
1. Reads your configuration.
2. Reads its **state** file (the record of what it believes exists).
3. Calls provider APIs to make reality match your configuration.
4. Updates the state to reflect reality.

You do **not** write "create a bucket, then attach a policy, then wait." You write "a bucket with this policy must exist." Terraform computes the steps and their order from a **dependency graph**.

### Declarative vs procedural (misconception #1)

A common mistake is treating Terraform like a shell script that runs top-to-bottom. It does not. Resource *order in the file is irrelevant*; ordering comes from **references** (dependencies). Only dependencies force order. This is why `resource "b" "x"` can appear above `resource "a" "y"` yet still run after it if `b` references `a`.

### Terraform architecture

```
┌────────────────────────────┐
│  Terraform Core (Go binary)│  reads HCL, builds graph, diffs state, plans
└──────────────┬─────────────┘
               │ gRPC
     ┌─────────┴──────────┬─────────────────┐
┌────▼─────┐        ┌─────▼──────┐    ┌──────▼──────┐
│aws prov. │        │azure prov. │    │ gcp provider│  separate plugins (binaries)
└────┬─────┘        └─────┬──────┘    └──────┬──────┘
     │ REST               │ REST             │ REST
   AWS API            Azure API         GCP API
```

- **Core**: parses config, builds the graph, compares desired vs. current (state), and produces a plan. Core knows nothing about AWS specifically.
- **Providers**: plugins that translate Terraform resources into real cloud API calls. Downloaded by `terraform init`.
- **State**: the mapping between your resource addresses (e.g., `aws_s3_bucket.site`) and real object IDs (e.g., a bucket name). State is the *memory*.

### The core workflow (memorize)

| Command | What it does | Talks to cloud? |
|---|---|---|
| `terraform init` | Downloads providers/modules, sets up the backend | Yes (downloads) — not your infra |
| `terraform fmt` | Rewrites files to canonical style | No |
| `terraform validate` | Static syntax/type check | No |
| `terraform plan` | Computes the diff (plan) | Yes (reads current state/API) |
| `terraform apply` | Executes the plan | Yes |
| `terraform destroy` | Removes managed resources | Yes |

### Plan symbols (learn to read these)

- `+` will **create**.
- `~` will **update in place**.
- `-` will **destroy**.
- `-/+` will **replace** (destroy then create) — *dangerous*; investigate.
- `+/-` will **replace** in the other order (`create_before_destroy`).
- `<=` reads a **data source**.

### The cloud-free lab

`labs/00-local-basics/main.tf` builds locals and a `check` block — no provider, no cloud:

```hcl
locals {
  names = [
    "${var.project}-network",
    "${var.project}-compute",
    "${var.project}-observability"
  ]
  by_name = { for name in local.names : name => upper(name) }
}

check "valid_project_name" {
  assert {
    condition     = can(regex("^[a-z0-9-]+$", var.project))
    error_message = "project must contain lowercase letters, numbers, and hyphens only."
  }
}
```

## 3. Hands-on build

From the repo root:

```bash
cd labs/00-local-basics
terraform fmt -recursive
terraform init -backend=false
terraform validate
terraform plan
terraform test
```

**Predict before you run `plan`**: how many outputs exist, and whether any resource is created (answer: no resources — outputs only, plus a check assertion).

Expected shape:

```
Changes to Outputs:
  + name_map = { "demo-compute" = "DEMO-COMPUTE", ... }
  + names    = [...]
```

`terraform test` should print `1 passed, 0 failed.` (this is the repo's native-test smoke test — the exact count is verified in CI).

## 4. Real-time task

**Task:** Prove you can distinguish *configuration* from *state*.
1. Run `terraform apply -auto-approve`.
2. Inspect `terraform.tfstate` (it now exists locally) with `terraform show`.
3. Delete `terraform.tfstate` and run `terraform plan` again.
4. Add a note to your log: what changed between the two plans and why.

Acceptance: you can explain that deleting state makes Terraform "forget" what it managed (outputs recompute, but a real cloud resource would be orphaned — Terraform would try to recreate it).

## 5. Mini-project

Create `practicals/00-hello-tf/` with a single `main.tf` that:
- Declares `required_version` and a `terraform_data` resource whose `input` is your name.
- Declares an output `greeting = "Hello, ${terraform_data.me.input}"`.

Run `fmt → init -backend=false → validate → plan → apply → output`, then `destroy` and confirm `terraform show` is empty. This anchors the full lifecycle in your memory.

## 6. Break/fix lab

**Introduce a fault:** in `main.tf`, change `check` condition to `can(regex("^[A-Z]+$", var.project))`.

**Symptom:** `plan`/`validate` surfaces a check warning, and `terraform test` fails its `valid_project` run because the project is lowercase.

**Diagnosis:** run `terraform validate` and read the assertion; run `terraform test` to see which run failed.

**Root cause:** the regex now requires uppercase, contradicting the lowercase project name.

**Fix:** revert the regex to `^[a-z0-9-]+$` and re-run `terraform validate` + `terraform test`.

## 7. Plan reasoning

Before running, write:
- Resources to create: **0** (locals + check only).
- Outputs to create: **2** (`names`, `name_map` via `outputs.tf`).
- Replacements/destroys: **0**.
- Unknown values: none at plan time (locals are known).
Then run `terraform plan` and compare. Practicing prediction is the single highest-value Terraform habit.

## 8. Production notes

- **State is sensitive** — it can hold plaintext secrets. Never commit it; use remote state with encryption + locking (Day 17).
- **Never `apply` without reviewing `plan`** — a surprise `-/+` on a database is data loss.
- **Pin versions** — unpinned providers can change plans silently (Day 04).
- **CI ≠ deployment** — a green pipeline validates config; it does not prove runtime health.
- This lab is free; anything touching AWS (NAT, ALB, RDS, EKS) bills hourly — destroy it.

## 9. Interview practice (answer aloud)

1. **Q:** What does declarative mean in Terraform?
   **A:** I declare the desired end state; Terraform computes and orders the steps from the dependency graph. I don't script the sequence.
2. **Q:** What is Terraform state and why is it important?
   **A:** It maps config addresses to real resource IDs and caches attributes. It's how Terraform knows what it owns; without it, Terraform would try to recreate everything.
3. **Q:** Why is file order irrelevant?
   **A:** Ordering comes from references, not line position. References form the DAG that drives creation order.
4. **Q:** What's the difference between `terraform validate` and `terraform plan`?
   **A:** `validate` is static (syntax/types, no API); `plan` refreshes state and calls provider APIs to compute a real diff.
5. **Q (scenario):** `plan` shows `-/+` on a production RDS instance. What do you do?
   **A:** Stop. Read which attribute forces replacement, check `lifecycle`/`prevent_destroy`, and search for an in-place path. Never apply a forced DB replacement without a verified migration/backup plan and approval.

## 10. Exit criteria & self-assessment

- [ ] Explained IaC, declarative model, and the lifecycle without notes.
- [ ] Ran the full local lifecycle on `labs/00-local-basics`.
- [ ] Explained why state must not be committed.
- [ ] Read the plan symbols correctly.
- [ ] Fixed the break/fix fault.

Score (0–2 each): understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Next: [Day 02 — CLI Workflow](./day-02-cli-workflow.md)
- Lab: [`../labs/00-local-basics/`](../labs/00-local-basics/)
- Standard: [`../DAILY_LESSON_STANDARD.md`](../DAILY_LESSON_STANDARD.md)
