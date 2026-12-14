# Day 53 — Landing Zones and Account Baselines

| Field | Value |
|---|---|
| **Day** | 53 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 46, 52. |
| **Cost** | Baseline services (GuardDuty, Config, log storage) bill modestly; plan-only for practice. |
| **Working dir** | `modules/` (create `account-baseline`) |

## 1. Learning objectives

By the end you can:
1. Define what a landing zone/baseline includes (logging, security, networking, guardrails).
2. Codify a per-account baseline module (CloudTrail, Config, GuardDuty, default tags, budgets).
3. Explain AWS Control Tower vs custom Terraform baselines.
4. Recognize what should be central (org-level) vs per-account.

## 2. Concept

### What a landing zone provides

| Layer | Baseline contents |
|---|---|
| Identity | SSO/Identity Center, permission sets |
| Logging | Org CloudTrail, centralized log archive (S3), VPC Flow Logs |
| Security | GuardDuty, Security Hub, Config, Access Analyzer |
| Network | IPAM/VPC design, central egress (Transit Gateway), DNS |
| Guardrails | SCPs, tag policies, budgets, quotas |
| Account defaults | default_tags, KMS, backup plan |

### A minimal baseline module

```hcl
# modules/account-baseline/main.tf (excerpt)
resource "aws_cloudtrail" "org" {
  name                          = "org-trail"
  s3_bucket_name                = var.log_bucket
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true
}

resource "aws_guardduty_detector" "this" {
  enable = true
}

resource "aws_config_configuration_recorder" "this" {
  name = "baseline"
  role_arn = aws_iam_role.config.arn
}

resource "aws_budgets_budget" "acct" {
  name         = "account-monthly"
  budget_type  = "COST"
  limit_amount = "200"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"
}

module "tags" {
  source      = "../modules/tags"
  project     = var.project
  environment = var.environment
  owner       = var.owner
}
```

### Control Tower vs custom (misconception #1)

- **Control Tower**: AWS-managed, GUI-driven, standardized controls/landing zone; faster governance, less flexible IaC-first.
- **Custom Terraform baseline**: full IaC control, composable, but you own the security posture.
- Many orgs use **Control Tower for org scaffolding** + **Terraform for workload/platform baselines**. They're complementary, not either/or.

### Central vs per-account (misconception #2)

- **Central (org/management):** CloudTrail org trail, SCPs, central log bucket, SSO.
- **Per-account:** GuardDuty/Config detectors, budgets, default tags, KMS keys, backup plans.
Don't duplicate central resources per account; do enforce per-account security.

## 3. Hands-on build

Create `modules/account-baseline` with CloudTrail + GuardDuty + budget + tags. Validate:

```bash
cd modules/account-baseline
terraform init -backend=false
terraform validate
```

**Predict:** trail `+1`, detector `+1`, budget `+1`, tag defaults applied. Cost: trail (free for one), GuardDuty (usage-based), log storage.

## 4. Real-time task

**Task:** Enforce defaults across accounts.
1. Add the tags module as `default_tags` via the provider block in a baseline.
2. Add a budget at 80%/100%.
3. Show a plan where new resources inherit tags automatically.

Acceptance: new resources carry baseline tags without per-resource tagging; budget + trail present.

## 5. Mini-project

Document a landing-zone design (`docs/landing-zone.md`):
- Account list (management/security/shared/dev/stage/prod).
- Central vs per-account responsibilities.
- Baseline module contents per account.
- SCP examples (region lock, protect CloudTrail).

Deliverable: design doc + baseline module used in at least one env.

## 6. Break-fix lab

**Fault:** GuardDuty is enabled per account but findings aren't aggregated/visible to the security team.

**Symptom:** no central visibility of findings.

**Diagnosis:** check GuardDuty admin/delegated-account config in Organizations.

**Root cause:** detectors created independently; no org admin delegation.

**Fix:** designate a GuardDuty delegated admin in the security account (org-managed detectors) and aggregate findings; adjust baseline to use the org configuration.

## 7. Plan reasoning

Predict: baseline module per account → trail/detector/budget each. Enabling org trail centrally is `+1` in management; per-account detectors are `+1` each. Changing default tags shows on new resources, not retroactively on existing ones unless the provider updates them. Write predictions.

## 8. Production notes

- **Centralize** org trail/log bucket/SSO/SCPs; **per-account** detectors/budgets/tags.
- **GuardDuty/Security Hub/Config** in every account; aggregated in security account.
- **budgets + tag policies** for cost/governance.
- **Baseline as a module** applied at account creation (account factory).
- **Cost**: security services are usage-based; log retention drives storage cost.

## 9. Interview practice (answer aloud)

1. **Q:** What is a landing zone?
   **A:** The pre-configured, governed foundation for accounts: identity, logging, security services, networking, guardrails, defaults.
2. **Q:** Control Tower vs Terraform baselines?
   **A:** Control Tower standardizes org governance via AWS tooling; Terraform baselines give IaC control; often used together.
3. **Q:** Which controls are central vs per-account?
   **A:** Central: org CloudTrail, SCPs, log bucket, SSO. Per-account: GuardDuty/Config/security hub membership, budgets, tags, KMS.
4. **Q:** How do you enforce consistent tags?
   **A:** `default_tags` in the provider within a baseline + tag policies/SCPs; tags inherited by new resources.
5. **Q (scenario):** New accounts lack CloudTrail and budgets. Fix?
   **A:** Apply the account-baseline module (or Account Factory customization) at provisioning so every account gets trail/budget/GuardDuty automatically.

## 10. Exit criteria & self-assessment

- [ ] Defined landing-zone layers.
- [ ] Built a baseline module.
- [ ] Separated central vs per-account controls.
- [ ] Documented the design.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 52](./day-52-multi-account-aws.md) · Next: [Day 54 — Private Modules](./day-54-private-modules.md)
