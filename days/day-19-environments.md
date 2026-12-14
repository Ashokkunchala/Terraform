# Day 19 — Environments

| Field | Value |
|---|---|
| **Day** | 19 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Days 16–18. |
| **Cost** | None to design; applying creates per-environment resources (billable). |
| **Working dir** | repo design — `projects/` patterns |

## 1. Learning objectives

By the end you can:
1. Compare three environment strategies: **workspaces**, **directory-per-env**, and **separate repos/stacks**.
2. Justify why workspaces are **not** a security/blast-radius boundary.
3. Implement environment isolation with separate state and variable files.
4. Choose a promotion model (dev → staging → prod) with reviewed plans.

## 2. Concept

### The three strategies

| Strategy | Isolation | State | Best for | Watch out |
|---|---|---|---|---|
| **Workspaces** (`terraform workspace`) | Weak — same backend/config, separate state per workspace | Same bucket, different key per workspace | quick ephemeral/testing | not a security boundary; easy to `apply` to wrong workspace |
| **Directory per env** (`envs/dev`, `envs/prod`) | Strong — separate roots/config/state | Separate backend keys/buckets | most teams | some duplication unless using modules |
| **Separate repos/stacks** | Strongest — separate pipelines/credentials | Fully separate | regulated / multi-team | coordination overhead |

**Rule of thumb:** use **directory-per-environment** (or separate stacks) for anything real. Use workspaces only for cheap, short-lived variants (e.g., per-feature test environments) where a wrong-target apply is low-risk.

### Workspaces in practice

```bash
terraform workspace new dev
terraform workspace new prod
terraform workspace list
terraform workspace select prod
```

```hcl
locals {
  env = terraform.workspace    # "dev" | "prod"
}
```

The same config, same backend, different `terraform.tfstate.d/<workspace>/` keys (or `env:/` prefix in S3). The code paths and IAM role are identical — that's the risk.

### Directory-per-env pattern

```
envs/
  dev/
    backend.tf        # key = app/dev/terraform.tfstate
    terraform.tfvars  # environment = "dev", smaller sizes
  prod/
    backend.tf        # key = app/prod/terraform.tfstate
    terraform.tfvars  # environment = "prod", HA sizes
modules/
  app/                # shared module
```

Each env root calls the same module but has its own state and backend key. This gives a **hard blast-radius boundary**: a `prod` apply cannot touch `dev` state.

### Variable strategy per env

- Keep **environment-agnostic defaults** in the module.
- Put **environment-specific values** in each root's `terraform.tfvars` (no secrets).
- Use distinct **IAM roles** per env so credentials also enforce the boundary.

### Promotion model

```
feature branch → PR (plan on dev) → merge → apply dev → promote (same commit) → plan/apply staging → approve → prod
```

Apply the **same commit** through each env so what you tested is what you ship. Never let prod diverge from code via manual edits (drift, Day 47).

### Common misconceptions

- **"Workspaces isolate environments securely."** No — they share backend, provider config, and code; permissions and blast radius are not separated.
- **"One state file for all envs is fine."** No — a single state means a single failure/锁定 domain and huge blast radius.
- **"Promotion means copy-pasting config."** No — promote the same artifact/commit and change only env-specific values.

## 3. Hands-on build

Explore the repo's posture: `projects/*` are **separate roots** (directory-per-project), each with its own README and plan/apply steps — the recommended pattern.

Simulate workspace vs directory in `practicals/19-environments/`:

```bash
mkdir practicals/19-environments && cd practicals/19-environments
```

Create `main.tf`:

```hcl
terraform {
  required_version = ">= 1.9.0"
}

variable "environment" { type = string }

resource "terraform_data" "env" {
  input = { environment = var.environment }
}

output "where" { value = terraform_data.env.input.environment }
```

Demonstrate workspaces:

```bash
terraform init -backend=false
terraform workspace new dev
terraform apply -auto-approve -var="environment=dev"
terraform workspace new prod
terraform apply -auto-approve -var="environment=prod"
terraform workspace list
terraform workspace select dev
terraform output where    # shows "dev"
```

**Predict:** each workspace has independent state; switching back to `dev` shows its own output. The config is identical — only the workspace/var differs.

## 4. Real-time task

**Task:** Convert the workspace demo to directory-per-env.
1. Create `envs/dev/main.tf` and `envs/prod/main.tf`, each calling a shared `../..//modules/env` (or duplicate the small config with distinct backend keys).
2. Give each a different backend `key` (or leave local for the exercise) and a `terraform.tfvars` with `environment`.
3. Show that editing `envs/prod` cannot affect `envs/dev` state.

Acceptance: two independent state files/keys; a change in one env's vars leaves the other untouched.

## 5. Mini-project

Design an environment layout doc + skeleton:

```
projects/app/
  modules/app/            # shared
  envs/dev/{main.tf,backend.tf,terraform.tfvars}
  envs/prod/{main.tf,backend.tf,terraform.tfvars}
```

- `backend.tf` uses partial `backend "s3" {}` + `-backend-config` per env (Day 17).
- Add a `Makefile` or `.ps1` with targets `plan-dev`, `plan-prod`, `apply-dev`, `apply-prod` that pass the right `-backend-config`/`-var-file`.
- Document why prod has a separate role and approval.

Deliverable: runnable `validate` in both env roots.

## 6. Break/fix lab

**Fault:** run `terraform workspace select prod` fails because `prod` doesn't exist, or you `apply` in the wrong workspace.

**Symptom:** `Workspace "prod" doesn't exist` or resources appear in the wrong state.

**Diagnosis:** `terraform workspace show` to confirm current workspace before any apply.

**Root cause:** workspace not created or wrong selection.

**Fix:** `terraform workspace new prod`, then guard automation with an explicit `terraform workspace show` check before `apply`.

## 7. Plan reasoning

Predict: in workspace model, `plan` in `dev` vs `prod` differ only by variable values; state is separate but code/role identical. In directory model, `plan` in `envs/prod` reads only prod state. Write what changes and what each env can and cannot affect.

## 8. Production notes

- **Directory-per-env for real workloads** — hard state boundaries.
- **Separate IAM role per env** so credentials enforce isolation, not just convention.
- **Guard automation**: assert the target account/workspace before `apply` (Day 41).
- **Cost**: dev should be smaller (single NAT, smaller instances); prod multi-AZ. See Day 45.
- **Never share one state across environments** — a bad plan becomes a multi-env outage.

## 9. Interview practice (answer aloud)

1. **Q:** Workspaces vs directory-per-env?
   **A:** Workspaces share code/backend/role with separate state — weak isolation. Directory-per-env gives separate roots/state/roles — strong boundaries.
2. **Q:** Are workspaces a security boundary?
   **A:** No. Same credentials/config; a wrong-target apply is easy. Use separate roots/accounts for real isolation.
3. **Q:** How do you promote changes safely?
   **A:** Apply the same commit through dev → staging → prod with reviewed plans and approvals, changing only env-specific values.
4. **Q:** Why is one giant state bad?
   **A:** Large blast radius, slow plans, lock contention, and any mistake affects everything.
5. **Q (scenario):** A dev change appears in prod. What went wrong?
   **A:** Shared state or shared code path without boundaries — likely workspaces misused or a shared root. Split into directory-per-env with separate state and roles.

## 10. Exit criteria & self-assessment

- [ ] Compared the three environment strategies.
- [ ] Demonstrated workspaces and their limitation.
- [ ] Built a directory-per-env skeleton.
- [ ] Defined a promotion model.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 18](./day-18-state-operations.md) · Next: [Day 20 — Modules Fundamentals](./day-20-modules-fundamentals.md)
- See also: [Day 49 — Workspaces & State Boundaries](./day-49-workspaces-and-state-boundaries.md)
