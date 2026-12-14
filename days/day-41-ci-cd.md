# Day 41 — CI/CD for Terraform

| Field | Value |
|---|---|
| **Day** | 41 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 17, 24; a GitHub repo. |
| **Cost** | GitHub Actions free tier is ample; AWS costs only if a workflow applies real infra. |
| **Working dir** | `.github/workflows/` |

## 1. Learning objectives

By the end you can:
1. Explain the Terraform CI/CD pipeline stages: fmt → lint → validate → plan → (approval) → apply.
2. Read and extend the repo's `terraform-checks.yml`.
3. Design plan-on-PR + apply-on-merge, with environment protection and OIDC to AWS.
4. Avoid the classic CI dangers (auto-apply to prod, state lock collisions).

## 2. Concept

### The pipeline shape

```
PR opened  ──► fmt -check ─► tflint ─► validate (matrix) ─► plan ─► post plan as PR comment
                                                                    │
merge to main ──► (manual approval) ──► apply ──► post-apply checks
```

### The repo's workflow (`.github/workflows/terraform-checks.yml`)

Key elements already present:
- **fmt check**: `terraform fmt -check -recursive`.
- **validate matrix** across 6 roots (`labs/00-local-basics`, `labs/01-s3-static-data`, `modules/tags`, `modules/naming`, the two projects) with pinned Terraform.
- **test**: `terraform test` in `labs/00-local-basics`.
- **Checkov** as a **soft-fail** (`--soft-fail`) security scan.

Sample extraction:

```yaml
name: terraform-checks
on:
  pull_request:
  push:
    branches: [main]

jobs:
  fmt:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
        with: { terraform_version: "1.9.8" }
      - run: terraform fmt -check -recursive

  validate:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        root: [labs/00-local-basics, labs/01-s3-static-data, modules/tags, modules/naming]
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
        with: { terraform_version: "1.9.8" }
      - run: terraform init -backend=false
        working-directory: ${{ matrix.root }}
      - run: terraform validate
        working-directory: ${{ matrix.root }}
```

### Plan on PR, apply on merge (the safe pattern)

```yaml
  plan:
    if: github.event_name == 'pull_request'
    needs: validate
    permissions: { id-token: write, contents: read, pull-requests: write }
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: arn:aws:iam::123456789012:role/gha-tf-plan
          aws-region: us-east-1
      - run: terraform init
        working-directory: environments/prod
      - run: terraform plan -out=tfplan
        working-directory: environments/prod
```

### OIDC, not static keys (misconception #1)

Use GitHub OIDC (`aws-actions/configure-aws-credentials` with `role-to-assume`) instead of long-lived access keys. The IAM role trust policy restricts to your repo/branch/environment.

### Plan/apply parity (misconception #2)

A plan computed on a PR can be **stale** by the time it's applied later. Safe pattern: **`terraform plan` on latest main immediately before apply** (or plan artifact applied in the same job on merge), and enable state locking so concurrent applies fail fast.

### Classic CI dangers

| Danger | Mitigation |
|---|---|
| Auto-apply to prod on merge | Environment protection rules + manual approval |
| Concurrent applies | Backend locking (Day 17) |
| Stale plan applied | Re-plan on latest main before apply |
| Secrets in logs | `sensitive`, no `-var` echo, OIDC |
| `fmt` drift failing late | Run fmt in pre-commit + CI |

## 3. Hands-on build

Read the existing workflow and run the same checks locally:

```bash
terraform fmt -check -recursive
```

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform validate
terraform test
```

**Predict:** all pass (this is the baseline verified earlier — fmt exit 0, validate OK, test 1 passed).

## 4. Real-time task

**Task:** Add a `tflint` job.
1. Add a job using `terraform-linters/setup-tflint@v4` and `tflint --init && tflint --recursive`.
2. Push a PR; confirm it runs and fails on a deliberate lint error, passes when fixed.

Acceptance: tflint job green on clean code; red on a known lint issue.

## 5. Mini-project

Write `.github/workflows/terraform-plan.yml` implementing plan-on-PR for one root with:
- OIDC to an AWS role (document the trust policy).
- `terraform plan -out=tfplan` and upload the artifact.
- PR comment with the plan summary.

Deliverable: workflow + the IAM trust policy snippet in `docs/oidc-trust.md`.

## 6. Break/fix lab

**Fault:** two PRs merge quickly; the second `apply` fails with a state lock error.

**Symptom:** `Error acquiring the state lock` in CI.

**Diagnosis:** backend lock held; identify the workflow run holding it.

**Root cause:** concurrent applies without serialization.

**Fix:** use GitHub Actions `concurrency: group: tf-prod, cancel-in-progress: false` + backend lock; re-run after the first completes. NEVER delete the lock manually unless the holder is truly dead.

## 7. Plan reasoning

CI reasoning isn't about `terraform plan` resources but about **workflow diffs**: adding a job → new job appears; changing `terraform_version` → all jobs use the new version. Predict what a workflow edit changes before pushing.

## 8. Production notes

- **OIDC roles** per environment (plan vs apply, dev vs prod), least privilege.
- **Environment protection** + required reviewers for prod apply.
- **Concurrency locks** + backend locking.
- **Plan artifact** applied in the same workflow for parity.
- **Cache providers** for speed; pin action versions and Terraform version.
- **Cost**: Actions minutes only; AWS only on apply.

## 9. Interview practice (answer aloud)

1. **Q:** Describe your Terraform CI/CD pipeline.
   **A:** fmt → lint → validate (matrix) → plan on PR (posted/approved) → apply on merge with manual approval, OIDC creds, and backend locking.
2. **Q:** How do you authenticate CI to AWS?
   **A:** GitHub OIDC federation to an IAM role scoped to repo/branch/environment — no static keys.
3. **Q:** How do you prevent state lock collisions?
   **A:** Backend locking + workflow concurrency group (no cancel-in-progress) so applies serialize.
4. **Q:** Why re-plan before apply?
   **A:** A PR-time plan can be stale; re-planning on latest main (or same-job apply) ensures the shown plan matches what's applied.
5. **Q (scenario):** CI `plan` shows no changes but a teammate's manual apply changed things. What happened?
   **A:** Drift between their apply and CI's state view or stale plan; re-plan on latest state and investigate drift (Day 47).

## 10. Exit criteria & self-assessment

- [ ] Explained the pipeline stages and repo workflow.
- [ ] Added/extended a CI job.
- [ ] Designed OIDC + approval + locking.
- [ ] Diagnosed a lock/stale-plan scenario.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 40](./day-40-eks-production.md) · Next: [Day 42 — Terraform Testing](./day-42-terraform-testing.md)
- Reference: [`../.github/workflows/terraform-checks.yml`](../.github/workflows/terraform-checks.yml)
