# Day 49 — Workspaces and State Boundaries

| Field | Value |
|---|---|
| **Day** | 49 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 16–17, 24. |
| **Cost** | No AWS cost for planning this lesson; use `terraform workspace` locally. |
| **Working dir** | `practicals/` / repo root |

## 1. Learning objectives

By the end you can:
1. Use `terraform workspace` for lightweight environment separation.
2. Decide workspaces vs **separate state per environment** (directories) vs Terragrunt/root modules.
3. Explain why workspaces are not a security boundary.
4. Design state boundaries by lifecycle/criticality/ownership.

## 2. Concept

### Workspaces

```bash
terraform workspace list
terraform workspace new dev
terraform workspace new prod
terraform workspace select dev
terraform plan
```

`terraform.workspace` is available in config:

```hcl
locals {
  env  = terraform.workspace
  size = local.env == "prod" ? "db.t3.medium" : "db.t3.micro"
}
```

Each workspace has its **own state** but **shares the same config/backend** (and typically the same account/region). Good for **identical** stacks with small differences.

### Workspaces vs separate directories (misconception #1)

| Approach | Isolation | Best for |
|---|---|---|
| **Workspaces** | separate state, same code/backend | identical envs, minor differences |
| **Separate root dirs** (`environments/dev`, `environments/prod`) | separate state, separate code/vars | different composition/permissions |
| **Terragrunt** | generated roots per env | heavy DRY multi-account |

Workspaces are **not** a security boundary: same credentials/account risks touching any workspace. For strong prod isolation, use **separate accounts** (Day 52) and separate state.

### Workspace pitfalls (misconception #2)

- Easy to apply in the **wrong** workspace (`terraform workspace show` first).
- Backend keys are shared; a bad `terraform.workspace` conditional can leak prod sizing into dev.
- CI must set the workspace explicitly; don't rely on local default.

### State boundaries by design

Split state when resources have **different lifecycles, blast radius, or owners**:

| Boundary | Example |
|---|---|
| Network (long-lived) | VPC, subnets — separate state, rarely changed |
| Data (protected) | RDS, S3 — separate, `prevent_destroy` |
| App/compute (frequent) | ECS/EKS worklodas — changes often |
| Per environment/account | dev/stage/prod distinct |

Smaller states = smaller blast radius, faster plans, independent applies. Too many states = orchestration overhead — balance.

## 3. Hands-on build

```bash
cd labs/00-local-basics
terraform init
terraform workspace new dev
terraform workspace new prod
terraform workspace show            # dev
terraform plan                       # note effect if any on locals
terraform workspace select prod
terraform workspace show
```

**Predict:** each workspace isolates state; no infra created (local lab). Switching workspace changes the state used.

## 4. Real-time task

**Task:** Environment-aware config via workspace.
1. Add `local.env = terraform.workspace` and a size/name difference.
2. `plan` in `dev` vs `prod`; confirm different outputs.
3. Demonstrate the wrong-workspace risk: `terraform workspace show` before apply.

Acceptance: dev/prod plans differ predictably; you can state the wrong-workspace safeguard.

## 5. Mini-project

Restructure a project into boundaries:
- Split `network` (own state) from `app` (own state).
- Use `terraform_remote_state` or outputs/SSM to pass VPC IDs.
- Document why each boundary exists.

Deliverable: two roots + data sharing + `docs/state-boundaries.md`.

## 6. Break-fix lab

**Fault:** CI applies prod changes into the `default` workspace because the workspace wasn't set.

**Symptom:** prod state (or default) changed unexpectedly; dev/prod confused.

**Diagnosis:** `terraform workspace show` in the job; inspect which state key changed in the backend.

**Root cause:** missing explicit `terraform workspace select prod` in CI.

**Fix:** set the workspace in the pipeline (or `TF_WORKSPACE=prod`), add a guard that fails if workspace ≠ expected, and prefer per-env separate state for prod.

## 7. Plan reasoning

Predict: workspaces don't change resources unless config reads `terraform.workspace`. Adding a workspace is a state operation, not infra. Predict the `local.env`-driven size difference between dev/prod plans. Write and verify.

## 8. Production notes

- **Explicit workspace** in CI; guard against wrong-workspace applies.
- **Prod isolation** via separate account/state, not just a workspace.
- **State boundaries** by lifecycle/blast radius/ownership.
- **Data sharing** via `remote_state`/SSM outputs, documented.
- **Cost**: structure doesn't cost; scoping avoids accidental prod-sized dev resources.

## 9. Interview practice (answer aloud)

1. **Q:** Workspaces vs separate directories?
   **A:** Workspaces share config/backend, separate state, good for identical envs; separate roots allow different composition/permissions.
2. **Q:** Are workspaces a security boundary?
   **A:** No — same credentials/account can touch any workspace; use separate accounts for isolation.
3. **Q:** How do you prevent applying to the wrong workspace?
   **A:** Explicit `terraform workspace select`/`TF_WORKSPACE` in CI plus a guard failing when workspace ≠ expected.
4. **Q:** When to split state?
   **A:** Different lifecycle/blast radius/owners — e.g., network vs data vs app, and per environment/account.
5. **Q (scenario):** One giant state is slow and risky. Approach?
   **A:** Decompose by lifecycle/ownership into smaller roots, share via `remote_state`/SSM outputs, keep prod isolated.

## 10. Exit criteria & self-assessment

- [ ] Used workspaces and switched correctly.
- [ ] Compared workspaces vs separate roots.
- [ ] Designed state boundaries.
- [ ] Prevented a wrong-workspace apply.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 48](./day-48-lifecycle.md) · Next: [Day 50 — Terraform Upgrades](./day-50-terraform-upgrades.md)
