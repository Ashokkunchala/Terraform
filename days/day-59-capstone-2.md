# Day 59 — Capstone 2: ECS Platform

| Field | Value |
|---|---|
| **Day** | 59 / 60 |
| **Level** | L5 — Capstone |
| **Time** | 90–120 min |
| **Prerequisites** | Days 25–38, 58. |
| **Cost** | Fargate + RDS + NAT + ALB. Highest steady-state cost — destroy promptly; use dev sizing. |
| **Working dir** | `projects/02-ecs-platform` |

## 1. Learning objectives

Ship a **complete container platform**:
1. VPC (private subnets, NAT, SGs) + ALB + ECR + ECS Fargate service + RDS.
2. HTTPS via ACM; least-privilege task/execution roles; secrets + logs.
3. Autoscaling, health checks, circuit breaker.
4. Documented architecture, cost, ops runbook; clean teardown.

## 2. Concept (composition)

```
Route 53/ALB (HTTPS) → target group → ECS Fargate service (private subnets)
                                            │ task role (S3/etc.)
                                            ├ execution role → ECR pull + Secrets + Logs
                                            ▼
                                         RDS (private, Multi-AZ in prod)
NAT/endpoints for egress; SGs: ALB→task, task→RDS
```

This is exactly `projects/02-ecs-platform` (`network.tf`, `database.tf`, `ecs.tf`, `modules/{vpc,alb,ecr,ecs}`).

### Controls to prove

- **Execution vs task roles** separated; execution can pull ECR/log/fetch secret.
- **Secrets**: RDS password in Secrets Manager; referenced in container `secrets`.
- **Logs** with retention; **alarms** (Day 46) optional.
- **Health check** path matches app; **circuit breaker + rollback**.
- **Autoscaling** target tracking CPU; `ignore_changes=[desired_count]`.
- **Multi-AZ** (prod) / dev sizing via variables.

## 3. Hands-on build

```bash
cd projects/02-ecs-platform
terraform init
terraform validate
terraform plan
terraform apply -auto-approve
```

Push an image (see `scripts/push-image.sh`), then confirm the service is stable:
```bash
aws ecs describe-services --cluster <c> --services <s> \
  --query 'services[0].{desired:desiredCount,running:runningCount,deployments:deployments[*].rolloutState}'
```

**Predict:** VPC + subnets + NAT + SGs, ALB + TG + listeners, ECR + lifecycle, ECS cluster/task/service, RDS. Largest cost: RDS + Fargate + NAT + ALB.

## 4. Real-time task (capstone verification)

1. `curl -I https://<alb-domain>` (or domain) → 200 via healthy targets.
2. `aws ecs describe-tasks ...` → running, container healthy.
3. Verify DB is private (no public IP) and task SG is the only allowed client on 5432.
4. Drive load → tasks scale out (autoscaling) and back.
5. Rolling update to a new image tag → new deployment stabilizes; verify no downtime.
6. `terraform destroy` and verify RDS (final snapshot policy) + ALB + NAT removed.

Acceptance: HTTPS serves healthy tasks; scaling + rolling deploy work; clean destroy.

## 5. Mini-project (deliverable)

`projects/02-ecs-platform/README.md` with:
- Architecture diagram, module graph, inputs/outputs.
- Security model (roles/SGs/secrets/public access).
- Ops runbook: scale/rollback/diagnose (Day 38), alarms.
- Cost estimate + levers (dev single-NAT/single-AZ; Fargate Spot).
- Teardown + state bootstrap reference.

Deliverable: runnable project + README + `fmt`/`validate` clean.

## 6. Break/fix lab

**Fault:** HTTPS listener created with a cert from the **wrong region** (ALB in us-east-1, cert in us-west-2).

**Symptom:** apply fails (`CertificateNotFound`) or listener unhealthy.

**Diagnosis:** confirm cert region vs ALB region.

**Root cause:** ACM cert must be in the ALB's region (only CloudFront needs us-east-1).

**Fix:** request/validate the cert in the ALB region; update the listener `certificate_arn`.

## 7. Plan reasoning

Predict: changing task image → new task definition revision + rolling deploy (no service replace). Changing RDS instance class → in-place with possible maintenance; changing `identifier` → replace (danger). Changing subnets/SG → in-place, tasks replaced. Changing NAT count → route changes. Write predictions before apply.

## 8. Production notes

- **Least privilege** roles; secrets in Secrets Manager; private RDS.
- **Circuit breaker + autoscaling + health checks + alarms**.
- **Multi-AZ** and HA in prod; dev-sized otherwise.
- **Cost**: RDS/Fargate/NAT/ALB dominate — right-size + lifecycle + destroy labs.
- **Teardown**: final snapshot on RDS; ALB/NAT removed.

## 9. Interview practice (answer aloud)

1. **Q:** Describe your ECS platform architecture.
   **A:** ALB (HTTPS/ACM) → Fargate service in private subnets (execution+task roles, secrets, logs) → private RDS; NAT/endpoints for egress; autoscaling + circuit breaker.
2. **Q:** How is the DB protected?
   **A:** Private subnets, no public IP, SG allows only the task SG, Secrets Manager password, Multi-AZ/backups in prod.
3. **Q:** How do you deploy a new version with no downtime?
   **A:** New immutable image tag + task definition revision, rolling deploy with health checks and circuit breaker; ALB drains old tasks.
4. **Q:** Execution vs task role here?
   **A:** Execution pulls ECR/writes logs/fetches secret; task role grants the app its AWS permissions.
5. **Q (scenario):** After deploy, 503s from the ALB. Approach?
   **A:** Check target health, task desired/running, health check path/port, SG ALB→task, and container logs; rollback if the new revision is bad.

## 10. Exit criteria & self-assessment

- [ ] Composed VPC+ALB+ECR+ECS+RDS.
- [ ] HTTPS + healthy tasks.
- [ ] Autoscaling + rolling deploy verified.
- [ ] Documented arch/ops/cost.
- [ ] Destroyed cleanly.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 58](./day-58-capstone-1.md) · Next: [Day 60 — Capstone 3 + Interview Bootcamp](./day-60-capstone-3-and-interview-bootcamp.md)
- Reference: [`../projects/02-ecs-platform/`](../projects/02-ecs-platform/)
