# Day 52 — Multi-Account AWS

| Field | Value |
|---|---|
| **Day** | 52 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 17, 49, 51; AWS Organizations access (or plan-only). |
| **Cost** | Account-level; practice plan-only unless you control a sandbox org. |
| **Working dir** | repo root / `bootstrap/` |

## 1. Learning objectives

By the end you can:
1. Structure environments as separate AWS accounts under Organizations.
2. Use `assume_role` providers + `role_arn` to apply into target accounts.
3. Explain state/credential isolation and the bootstrap (state bucket + lock per account).
4. Discuss SCPs as guardrails and CI's cross-account role design.

## 2. Concept

### Account-per-environment (why)

- **Blast radius**: a mistake in dev can't touch prod.
- **Billing**: clean per-account cost.
- **Security**: separate IAM/quota boundaries; SCPs.
- **Blast radius + compliance**: audit/prod isolation.

```
AWS Organizations
├── Management account (billing/SCP only; no workloads)
├── Security account (logs, GuardDuty admin)
├── Shared services (ECR, networking)
├── dev account
└── prod account
```

### Cross-account provider (`assume_role`)

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "prod"
  region = "us-east-1"

  assume_role {
    role_arn     = "arn:aws:iam::${var.prod_account_id}:role/TerraformDeployer"
    session_name = "terraform"
  }
}

module "prod_app" {
  source    = "./modules/app"
  providers = { aws = aws.prod }
}
```

The **calling principal** (CI role in the management/tooling account) must be trusted by the target account's role; the target role grants least-privilege to build the stack.

### Bootstrap per account (misconception #1)

Each target account needs its **own** state backend: S3 bucket (versioned, encrypted, public-blocked) + lock (DynamoDB `use_lockfile` or lock table) + the deployer role. You cannot share one bucket across accounts unless policies allow—prefer **per-account buckets** and cross-account logging to a central bucket.

```hcl
# run once per account (with that account's creds)
module "state" {
  source      = "../modules/state-bucket"
  bucket_name = "tfstate-${var.account_id}-${var.region}"
}
```

### SCPs as guardrails (misconception #2)

Terraform manages infra **within** accounts; **SCPs** enforce org-wide denies (e.g., block leaving org, disable CloudTrail, or region lock). SCPs are configured in the org/management account—not a substitute for good IAM, but a hard backstop.

### Credential model

- **CI**: OIDC → role in tooling account → `sts:AssumeRole` into target account roles.
- **Human**: SSO/permission sets → assumed roles; never long-lived keys.
- **Least privilege**: deployer role scoped to the services the stack uses.

## 3. Hands-on build

Plan a cross-account apply (plan-only unless you own a sandbox org):

```hcl
# environments/prod/main.tf (excerpt)
terraform {
  backend "s3" {
    bucket = "tfstate-111122223333-us-east-1"
    key    = "prod/app/terraform.tfstate"
    region = "us-east-1"
  }
}
```

```bash
cd environments/prod
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** provider assumes the prod role; resources target the prod account. Validate the trust policy and role ARN.

## 4. Real-time task

**Task:** Prove account targeting (sandbox).
1. Configure `assume_role` to a sandbox account's deployer role.
2. Create a tagged S3 bucket via `aws.prod` alias.
3. `aws sts get-caller-identity` inside the provider context (e.g., a `data "aws_caller_identity"`) → shows the target account ID.
4. Verify the bucket exists in the target account only.

Acceptance: writes land in the target account; caller identity confirms the assumed role.

## 5. Mini-project

Bootstrap module + doc:
- `modules/state-bucket`: versioned, SSE, public-block, TLS-only bucket policy.
- Document per-account bootstrap steps and the cross-account CI role trust.

Deliverable: reusable state-bucket module + `docs/multi-account.md`.

## 6. Break-fix lab

**Fault:** cross-account `apply` fails with `AccessDenied` on `sts:AssumeRole`.

**Symptom:** provider init error assuming the role.

**Diagnosis:** check the target role trust policy (principal must be the CI/tooling role), external ID/conditions, and the caller's `sts:AssumeRole` permission.

**Root cause:** trust policy doesn't allow the calling principal (or wrong role ARN/conditions).

**Fix:** update the target role trust to the exact CI role (with `aws:PrincipalArn`/external ID), grant `sts:AssumeRole` on the caller; retry.

## 7. Plan reasoning

Predict: switching a module's provider from default to `aws.prod` moves all its resources to the target account → effectively recreate there (migration). Per-account backend `key`/`bucket` changes point to different state. Write and verify the mapping before applying.

## 8. Production notes

- **Account per environment**; management account has no workloads.
- **Per-account backend** + deployer role; central logging bucket.
- **OIDC + assume_role** in CI; no long-lived keys.
- **SCPs** as hard guardrails (region lock, protect CloudTrail/org).
- **Cost**: separate billing per account; budgets per account.

## 9. Interview practice (answer aloud)

1. **Q:** Why separate AWS accounts per environment?
   **A:** Blast radius, security/IAM isolation, billing, quotas, and SCP guardrails.
2. **Q:** How does Terraform apply into another account?
   **A:** An aliased provider with `assume_role { role_arn = ... }`; the caller is trusted by the target role.
3. **Q:** Where does state live in multi-account?
   **A:** Per-account S3 bucket + lock (or a central bucket with cross-account policy); each account bootstrapped once.
4. **Q:** What do SCPs do that IAM can't?
   **A:** Org-wide hard denies that even account admins can't override (region lock, protect audit, prevent org exit).
5. **Q (scenario):** CI can plan but not apply in prod. Likely cause?
   **A:** The prod deployer role trust/permissions or the plan vs apply roles differ; verify `sts:AssumeRole` trust, the role used for apply, and least-privilege scope.

## 10. Exit criteria & self-assessment

- [ ] Explained account-per-env benefits.
- [ ] Configured an `assume_role` provider.
- [ ] Bootstrapped per-account state.
- [ ] Diagnosed an AssumeRole failure.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 51](./day-51-provider-aliases.md) · Next: [Day 53 — Landing Zones](./day-53-landing-zones.md)
