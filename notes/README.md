# Topic Notes (Basics to Advanced) — Terraform

Use these as quick reference notes. Each topic points to the day lesson and a hands-on lab/practical.

## 1. What is Terraform (IaC)
- **What:** Declarative IaC tool. You declare desired state in HCL; Terraform computes a plan and makes real infra match.
- **Core loop:** `init -> fmt -> validate -> plan -> apply` (and `destroy` for disposable).
- **Key idea:** idempotent + dependency graph + state.
- **Hands-on:** `labs/foundations` (`terraform init -backend=false && terraform plan && terraform test`).
- **Lesson:** `days/day-01-foundations.md`.

## 2. CLI workflow & commands
- `terraform fmt -recursive` (format), `init` (providers/backend/modules), `validate` (static), `plan -out=tfplan` (preview), `apply tfplan` (execute), `destroy`.
- Inspect: `show`, `state list/show`, `providers`, `graph`, `console`.
- **Lesson:** `days/day-02-cli-workflow.md`. **Cheat sheet:** `references/terraform-command-cheatsheet.md`.

## 3. HCL basics (resources, blocks, arguments)
- Resource: `resource "aws_s3_bucket" "this" { ... }` (type + name + config).
- Reference: `aws_s3_bucket.this.id` creates implicit dependency.
- **Lesson:** `days/day-03-hcl-syntax.md`, `days/day-05-resources.md`.

## 4. Providers & version pinning
- Provider = plugin that talks to an API. Pin in `required_providers`.
- Lock file `.terraform.lock.hcl` MUST be committed. Upgrade deliberately: `terraform init -upgrade`.
- **Lesson:** `days/day-04-providers.md`.

## 5. Variables, outputs, locals
- Variables = inputs (`type`, `description`, `default`, `validation`, `sensitive`).
- Locals = computed internal values. Outputs = stable contract for callers.
- Never hardcode region/account/creds; use variables.
- **Lessons:** `days/day-06-variables.md`, `day-07-outputs-and-locals.md`, `day-08-types.md`.

## 6. Expressions, functions, for_each/count
- Prefer `for_each` (stable keys) over `count` (index shift = destroy/recreate).
- Conditionals `cond ? a : b`; `dynamic` blocks for repeated nested blocks.
- **Lessons:** `days/day-09..14.md`. **Practical:** `practicals/02-for-each-vs-count`.

## 7. Dependencies & graph
- Implicit via references (preferred). `depends_on` only when hidden dependency exists.
- `terraform graph | dot -Tpng > graph.png` to visualize.
- **Lesson:** `days/day-15-dependency-graph.md`.

## 8. State (critical)
- State maps config addresses -> real resource IDs; contains sensitive values -> treat as secret.
- Commands: `state list/show/mv/rm`. Never hand-edit. Never commit.
- **Lesson:** `days/day-16-state-fundamentals.md`.

## 9. Remote state & locking
- Remote backend (S3 + DynamoDB lock / S3 native lock, AzureRM, GCS) for team: shared, locked, versioned, encrypted.
- Separate state per env/component (blast-radius). **Never one state for all prod.**
- **Lesson:** `days/day-17-remote-state.md`. **Project:** `projects/00-state-bootstrap`.

## 10. Drift, import, moved, taint/replace
- Drift = real world differs from state. Detect: `plan`/`plan -refresh-only`. Fix: codify or revert.
- Import existing: `import` block (TF >=1.5) or `terraform import`. Then reconcile config until plan clean.
- Rename/refactor safely: `moved` block (no destroy/recreate).
- Replace bad resource: `terraform apply -replace=ADDR` (not taint).
- **Lessons:** `days/day-18-state-operations.md`, `day-23-moved-blocks.md`, `day-24-import.md`, `day-47-drift-and-recovery.md`.

## 11. Modules
- Module = reusable folder of .tf. Inputs = variables, outputs = contract. Keep small/single-purpose.
- Pin module versions. Use semantic versioning. Avoid over-abstraction across clouds.
- **Lessons:** `days/day-20..22,54,55`. **Example:** `modules/vpc`.

## 12. Environments & workspaces
- Prefer separate dirs + separate state per env for real isolation; workspaces ok for simple cases but NOT a security boundary.
- **Lesson:** `days/day-19-environments.md`, `day-49-workspaces-and-state-boundaries.md`.

## 13. AWS core (real-world)
- VPC (subnets, routes, NAT, endpoints), SG/NACL, IAM least-privilege, EC2/ASG/ALB, S3 secure defaults, RDS, Lambda, ECR/ECS/EKS.
- Always: private by default, encryption, tagging, multi-AZ, least privilege.
- **Lessons:** `days/day-25..40`. **Projects:** `projects/01-static-site`, `02-ecs-platform`, `03-eks-platform`.

## 14. Security & secrets
- No secrets in code/tfvars/state/logs. Use SSM/Secrets Manager/Vault; mark `sensitive`.
- OIDC for CI (no long-lived keys). Least-privilege IAM. Scan: tfsec/checkov/tflint.
- **Lessons:** `days/day-28-iam.md`, `day-43-linting-and-security.md`, `day-44-policy-as-code.md`.

## 15. CI/CD for Terraform
- PR: fmt, init, validate, tflint, checkov, `plan -out` (save artifact). Apply only on approved merge from saved plan.
- Never auto-approve prod. Use remote state + lock + OIDC.
- **Lesson:** `days/day-41-ci-cd.md`.

## 16. Testing & quality
- `terraform test` (native). Validate plan for expected creates/replaces/destroys.
- `terraform fmt -check`, `validate`, tflint, checkov.
- **Lessons:** `days/day-42-terraform-testing.md`, `day-43-linting-and-security.md`.

## 17. Production concerns
- Cost: Infracost/budgets, right-size, destroy sandboxes. DR: backups, versioned state, runbooks.
- Upgrades: pin, bump one thing, read changelog, plan in non-prod.
- **Lessons:** `days/day-45-cost-engineering.md`, `day-48-disaster-recovery.md`, `day-50-terraform-cloud-and-hcp.md`.

## 18. Troubleshooting (real-time)
- Read the full error. Check: identity/creds, region/account, state lock, provider version, drift, graph cycles.
- Use: `TF_LOG=DEBUG`, `terraform validate`, `plan`, `state list`, `providers`.
- **Lesson:** `days/day-56-troubleshooting.md`. **Playbook:** `docs/REAL_WORLD_SCENARIOS.md`.
