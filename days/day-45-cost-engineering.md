# Day 45 — Cost Engineering

| Field | Value |
|---|---|
| **Day** | 45 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 05, 25–40; AWS sandbox or Cost Explorer. |
| **Cost** | This lesson is *about* cost; use `terraform plan`/infracost where possible, avoid long-lived applies. |
| **Working dir** | repo root |

## 1. Learning objectives

By the end you can:
1. Estimate `terraform plan` cost impact with Infracost (or manual mapping).
2. Identify the top cost drivers in this repo (NAT, RDS, EKS, Fargate, ALB, ECR).
3. Apply cost controls in Terraform: budgets, tagging, right-sizing, lifecycle, scheduled shutdown.
4. Explain fixed vs variable cost and where Terraform can/can't reduce spend.

## 2. Concept

### Cost drivers by service (typical)

| Resource | Billing model | Cost lever |
|---|---|---|
| NAT Gateway | hourly + per GB | one NAT for dev; endpoints for S3/DynamoDB; multi-AZ only in prod |
| RDS | instance-hours + storage + IOPS | right-size, Single-AZ dev, storage autoscaling cap, stop in dev |
| EKS control plane | **fixed $0.10/hr** | unavoidable; destroy labs |
| Fargate | vCPU/GB-hour | right-size task cpu/mem, Fargate Spot, scale down |
| ALB | hourly + LCU | consolidate, avoid idle LBs |
| ECR | storage GB-month | lifecycle policy (Day 36) |
| EC2 | instance + EBS | right-size, Spot, schedule off-hours |
| Data transfer | per GB egress | keep traffic in-region/AZ, CloudFront |

### Infracost

```bash
infracost breakdown --path .
infracost diff --path .          # shows monthly delta for a change
```

Add to CI: post `infracost comment github --path infracost.json --pull-request $PR` so every PR shows the cost delta.

### Budgets as code

```hcl
resource "aws_budgets_budget" "monthly" {
  name         = "monthly-total"
  budget_type  = "COST"
  limit_amount = "100"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = ["finops@example.com"]
  }
}
```

### Tagging for allocation

Consistent tags (`Project`, `Environment`, `Owner`) + `default_tags` (Day 19) let Cost Explorer/Budgets attribute spend. Tagging is the prerequisite for cost accountability.

### Common misconceptions

- **"Terraform can reduce any bill."** No — it provisions infra; savings require right-sizing/architecture (Spot, one NAT, lifecycle, serverless), which you encode in Terraform.
- **"Fixed costs are avoidable in code."** EKS control plane bills hourly regardless; only destroying avoids it.
- **"Multi-AZ everywhere is always worth it."** In dev, Single-AZ RDS + one NAT saves a lot; reserve HA for prod.

## 3. Hands-on build

Run a cost estimate on a project:

```bash
infracost breakdown --path projects/02-ecs-platform
```

**Predict:** ECS project's biggest items = Fargate tasks + NAT + RDS + ALB. Note fixed vs usage-based.

## 4. Real-time task

**Task:** Produce a cost delta for a PR.
1. `infracost diff --path projects/02-ecs-platform`.
2. Identify the top 2 line items and their levers.
3. Propose one change that reduces spend (e.g., dev Single-AZ RDS or single NAT) and show the new delta.

Acceptance: a cost-delta summary with named levers.

## 5. Mini-project

Add cost guardrails to a project:
- `aws_budgets_budget` at 80% and 100% thresholds.
- `default_tags` for allocation.
- A `terraform.tfvars.example` with `environment = "dev"` defaults that choose cheaper options (single NAT, Single-AZ RDS) via conditionals.

Deliverable: conditional dev defaults + budget + tag module wired in.

## 6. Break-fix lab

**Fault:** a dev environment bills unexpectedly high; `infracost` attributes most of it to NAT.

**Symptom:** high monthly cost for low traffic.

**Diagnosis:** `infracost breakdown` shows NAT hourly + data processing; check number of NAT gateways (`module.vpc.natgw_ids`).

**Root cause:** one NAT **per AZ** in dev.

**Fix:** parameterize NAT count (`single_nat_gateway = true` for dev) behind a variable; re-estimate — big drop.

## 7. Plan reasoning

Predict: adding `single_nat_gateway = true` replaces/removes NAT gateways (`-` for extras) and updates routes — a real cost reduction visible in `infracost diff`. Predict zero-AWS-resource changes are free. Write predictions.

## 8. Production notes

- **Guardrails**: budgets + anomaly alerts + allocation tags.
- **Right-size**: RDS/Fargate/EC2; Spot for non-critical; one NAT in dev.
- **Fixed vs variable** distinction drives decisions (EKS fixed).
- **Destroy labs**; schedule off-hours non-prod shutdown.
- **Cost in PRs** with Infracost for visibility.

## 9. Interview practice (answer aloud)

1. **Q:** How do you estimate Terraform cost changes?
   **A:** Infracost (`breakdown`/`diff`) against the plan, posted to PRs for visibility.
2. **Q:** Biggest avoidable cost in an ECS/RDS stack?
   **A:** NAT (per-AZ) and idle/oversized RDS + Fargate; single NAT + right-size + Single-AZ in dev.
3. **Q:** Fixed vs variable cost example?
   **A:** EKS control plane fixed $0.10/hr; nodes/NAT/data transfer variable.
4. **Q:** How do budgets help?
   **A:** Threshold alerts (e.g., 80%/100%) catch drift/anomalies early; pair with allocation tags.
5. **Q (scenario):** A PR adds a second NAT for "redundancy" in dev. Response?
   **A:** Clarify the HA requirement; dev can use a single NAT via a variable to cut cost, keep multi-AZ NAT for prod.

## 10. Exit criteria & self-assessment

- [ ] Estimated cost with Infracost.
- [ ] Identified top repo cost drivers.
- [ ] Added budget + tags.
- [ ] Demonstrated a cost-reducing change.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 44](./day-44-policy-as-code.md) · Next: [Day 46 — Observability](./day-46-observability.md)
