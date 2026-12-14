# Day 46 — Observability, Logging, and Secrets

| Field | Value |
|---|---|
| **Day** | 46 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 30, 33–40. |
| **Cost** | CloudWatch Logs/metrics/alarms modest; Secrets Manager ~$0.40/secret/mo + API calls. |
| **Working dir** | `modules/` (create alarm module) / `projects/02-ecs-platform` |

## 1. Learning objectives

By the end you can:
1. Provision CloudWatch log groups with retention and a metric filter.
2. Create CloudWatch alarms and an SNS topic for notifications.
3. Choose the right secrets store (SSM Parameter Store vs Secrets Manager) and wire rotation.
4. Explain what "observable" infra means in Terraform (logs, metrics, alarms, dashboards).

## 2. Concept

### The four You-should-provision

| Pillar | Terraform resource(s) |
|---|---|
| Logs | `aws_cloudwatch_log_group` (+ retention) |
| Metrics | native (from services) or `aws_cloudwatch_metric_alarm` |
| Alarms/notify | `aws_cloudwatch_metric_alarm` + `aws_sns_topic` + subscriptions |
| Dashboards | `aws_cloudwatch_dashboard` (optional) |

```hcl
resource "aws_sns_topic" "alerts" {
  name = "app-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "ecs_cpu" {
  alarm_name          = "app-ecs-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  threshold           = 80
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ECS"
  period              = 60
  statistic           = "Average"

  dimensions = {
    ClusterName = aws_ecs_cluster.this.name
    ServiceName = aws_ecs_service.app.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

### Logs retention is money (misconception #1)

Default log retention is **never expire**. Always set `retention_in_days` (14/30/90 by environment). This is both cost and compliance hygiene.

### Secrets: SSM vs Secrets Manager (misconception #2)

| | SSM Parameter Store | Secrets Manager |
|---|---|---|
| Cost | free (standard) | ~$0.40/secret/mo |
| Rotation | manual/custom | built-in rotation (Lambda) |
| Use | config/non-rotating secrets | DB creds, rotating secrets |

For RDS passwords, **Secrets Manager with rotation** (or RDS-integrated managed secret) is the right call. Don't put secrets in env plaintext or state without care.

```hcl
resource "aws_secretsmanager_secret" "db" {
  name                    = "app/db"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_rotation" "db" {
  secret_id           = aws_secretsmanager_secret.db.id
  rotation_lambda_arn = var.rotation_lambda_arn
  rotation_rules { automatically_after_days = 30 }
}
```

### What Terraform should and shouldn't own

- **Own**: log groups + retention, alarms, SNS, secret containers, parameters, dashboards-as-code.
- **Don't**: daily metric thresholds tuned per-incident, ad-hoc dashboards — iterate in observability tooling, then codify stable pieces.

## 3. Hands-on build

Create a reusable `modules/alarms` or inline in the ECS project:
- SNS topic + email subscription.
- Two alarms: ECS CPU > 80%, ALB 5xx > threshold.

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** SNS `+1`, subscription `+1`, alarms `+2`. Cost negligible; subscription needs email confirmation.

## 4. Real-time task

**Task:** Prove an alarm fires.
1. Apply alarms + SNS (confirm the email).
2. Lower the CPU threshold temporarily (e.g., 1%) and drive a bit of load, or use `aws cloudwatch set-alarm-state --state-value ALARM`.
3. Receive the SNS email.
4. Restore the real threshold.

Acceptance: transition to ALARM delivers a notification through the SNS topic.

## 5. Mini-project

Observability module:
- Inputs: cluster/service names, thresholds, retention, alert email.
- Outputs: alarm ARNs, topic ARN.
- Wire into ECS and document (log retention, metrics, alarms, secret stores).

Deliverable: `modules/observability` used by a project.

## 6. Break-fix lab

**Fault:** alarm added but never notifies.

**Symptom:** ALARM state but no email.

**Diagnosis:** check SNS subscription is `Confirmed` (`aws sns list-subscriptions-by-topic`), `alarm_actions` includes the topic ARN, and dimensions match the real metric.

**Root cause:** unconfirmed email subscription or wrong/missing dimensions.

**Fix:** confirm subscription, fix dimensions to the actual `ClusterName`/`ServiceName`, re-apply.

## 7. Plan reasoning

Predict: adding alarms is `+2` (no infra change). Changing retention on an existing log group updates in place. Deleting a log group (`-`) deletes logs — irreversible; the delete is real. Write predictions.

## 8. Production notes

- **Log retention** always set; centralize logs where possible.
- **Alarms on symptoms** (5xx, latency, saturation), routed to on-call via SNS/PagerDuty.
- **Secrets**: Secrets Manager + rotation for DB; SSM for config; never plaintext env/state.
- **Dashboards as code** for stable panels.
- **Cost**: logs/metrics/alarms are cheap relative to outage cost.

## 9. Interview practice (answer aloud)

1. **Q:** What observability resources does Terraform provision?
   **A:** Log groups w/ retention, metric alarms, SNS topics/subscriptions, secret/parameter containers, optional dashboards.
2. **Q:** SSM vs Secrets Manager?
   **A:** SSM: free, non-rotating config; Secrets Manager: paid, built-in rotation for DB creds etc.
3. **Q:** Why does log retention matter?
   **A:** Default is never-expire → unbounded cost/noise; set retention by environment.
4. **Q:** Alarm in ALARM but no notification — why?
   **A:** Unconfirmed subscription, missing `alarm_actions`, or wrong dimensions so it monitors nothing meaningful.
5. **Q (scenario):** How do you alert on ECS 5xx from the ALB?
   **A:** CloudWatch alarm on `HTTPCode_ELB_5XX_Count` (LoadBalancer dimension) → SNS → on-call.

## 10. Exit criteria & self-assessment

- [ ] Set log retention.
- [ ] Created an alarm + SNS notification.
- [ ] Chose and wired a secret store.
- [ ] Saw an alarm notify.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 45](./day-45-cost-engineering.md) · Next: [Day 47 — Drift](./day-47-drift.md)
