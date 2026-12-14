# Day 38 — ECS Operations

| Field | Value |
|---|---|
| **Day** | 38 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Day 37; AWS sandbox. |
| **Cost** | Same as Day 37 (Fargate/ALB/NAT/RDS). Destroy after practice. |
| **Working dir** | `projects/02-ecs-platform` |

## 1. Learning objectives

By the end you can:
1. Operate an ECS service: scale, redeploy, rollback, and read service events.
2. Use `terraform apply -replace` deliberately and understand its blast radius on tasks.
3. Diagnose the top ECS failure modes (image pull, secret, health check, capacity).
4. Configure ECS autoscaling + deployment safety in code.

## 2. Concept

### Operational commands (read these first in an incident)

```bash
aws ecs describe-services --cluster <c> --services app \
  --query 'services[0].{desired:desiredCount,running:runningCount,status:status,deployments:deployments[*].{status:status,desired:desiredCount,running:runningCount,rollout:rolloutState}}'

aws ecs list-tasks --cluster <c> --service-name app
aws ecs describe-tasks --cluster <c> --tasks <task-arn> \
  --query 'tasks[0].{last:lastStatus,stopReason:stoppedReason,containers:containers[*].{name:name,reason:reason,exit:exitCode}}'

aws logs tail /ecs/app --since 15m
```

`stoppedReason` + container `reason`/`exitCode` usually names the failure directly.

### Scaling and deployment controls

- **Service autoscaling** (target tracking CPU) — Day 37 mini-project.
- **Circuit breaker + rollback** — auto-revert on failed deployment.
- **`deployment_minimum_healthy_percent` / `deployment_maximum_percent`** — control rolling behavior.
- **`force_new_deployment = true`** — pull the same tag again (avoid with immutable tags).

### Targeted replacement (blast radius)

```bash
terraform apply -replace='aws_ecs_task_definition.app'
```

`-replace` on the task definition creates a new revision and updates the service — a rolling deploy, not an outage. Do **not** `-replace` the service or cluster casually; that can drop tasks.

### Common ECS failure modes

| Symptom | Likely cause |
|---|---|
| `CannotPullContainerError` | execution role ECR perms, wrong image, no egress |
| `ResourceInitializationError ... secrets` | execution role can't read secret / endpoint missing |
| Tasks healthy then stopped (health check) | app not listening on container port / wrong health path |
| `service unable to place a task` | insufficient capacity/SG/ENI in awsvpc, subnet IP exhaustion |
| 503 from ALB | target unhealthy, SG ALB→task, wrong target port |

### Common misconceptions

- **"`terraform destroy`/`apply` restarts tasks cleanly."** Changing the task definition rolls; destroying the service stops all tasks (outage).
- **"Scaling means changing `desired_count` in code."** A scaling policy owns capacity; set `ignore_changes` or manage scaling out-of-band.
- **"Force new deployment is harmless."** With mutable tags it can deploy unexpected code; prefer immutable tags.

## 3. Hands-on build

Plan the ECS project and identify the operationally important resources:

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan
```

Locate in code: circuit breaker, health check, log group retention, autoscaling (if present), and `ignore_changes` on `desired_count`.

**Predict:** no changes if applied; the key risk resources are service, task definition, and RDS.

## 4. Real-time task

**Task:** Recover from a bad deployment.
1. Deploy a broken image (e.g., one that exits or fails health).
2. Watch the service: new deployment tasks fail; circuit breaker rolls back.
3. Confirm `deployments` shows the previous revision `ACTIVE`/`COMPLETED` and the failed one `ROLLED_BACK`.
4. Fix the image/task def and redeploy.

Acceptance: automatic rollback observed; service returns to healthy at desired count.

## 5. Mini-project

Write an ECS runbook (`docs/ecs-runbook.md`) covering:
- Read service/task state.
- Diagnose pull vs secret vs health-check vs capacity.
- Roll back via `terraform apply -replace=aws_ecs_task_definition.app` with a known-good image.
- Scale manually (`aws ecs update-service --desired-count`) vs autoscaling.

Deliverable: tested runbook with real command outputs.

## 6. Break-fix lab

**Fault:** set the ALB health check to `/` but the app only serves `/healthz` (404 on root).

**Symptom:** tasks running but target group unhealthy → ALB 503; rolling deploy never stabilizes → circuit breaker rollback.

**Diagnosis:** `describe-target-health` unhealthy; task logs show 404 on `/`.

**Root cause:** health check path doesn't match the app.

**Fix:** set health check `path = "/healthz"` (or add a root route); redeploy.

## 7. Plan reasoning

Predict: changing `task_definition` image → new revision + rolling service update (no service replacement). Changing `desired_count` while a scaling policy exists → Terraform fights the policy (perpetual diff) unless `ignore_changes`. Changing service subnets → in-place update, tasks replaced. Write and verify.

## 8. Production notes

- **Circuit breaker + rollback** and **immutable tags** for safe deploys.
- **Autoscaling + `ignore_changes`** to avoid Terraform/policy conflicts.
- **Logs + metrics + alarms** (Day 46); ECS service CPU/mem and ALB 5xx.
- **Capacity**: watch ENI/IP limits in `awsvpc`; plan subnets with enough IPs.
- **Cost**: Fargate + ALB + NAT; scale to zero in non-prod off-hours where possible.

## 9. Interview practice (answer aloud)

1. **Q:** First commands when an ECS service is unhealthy?
   **A:** `describe-services` (deployments/events), `list-tasks`/`describe-tasks` (stoppedReason, container reason), and `logs tail` on the log group.
2. **Q:** How do you roll back a bad ECS deploy?
   **A:** Circuit breaker auto-rolls back; otherwise re-point the service to a known-good task definition revision (or `-replace` the task def with a good image).
3. **Q:** Why does Terraform keep showing a `desired_count` diff?
   **A:** A scaling policy changes it at runtime; add `lifecycle { ignore_changes = [desired_count] }` or manage capacity outside Terraform.
4. **Q:** What does `-replace=aws_ecs_task_definition.app` do?
   **A:** Creates a new task definition revision and triggers a rolling service deployment — targeted, not an outage.
5. **Q (scenario):** Tasks stop right after starting; `describe-tasks` shows a container exit code and reason. Next step?
   **A:** Read the reason/exit code and the container logs; fix the app/config/secret/permissions, then redeploy.

## 10. Exit criteria & self-assessment

- [ ] Read service/task state and events.
- [ ] Diagnosed pull/secret/health/capacity failures.
- [ ] Demonstrated circuit-breaker rollback.
- [ ] Wrote a tested ECS runbook.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 37](./day-37-ecs-fargate.md) · Next: [Day 39 — EKS Foundations](./day-39-eks-foundations.md)
- Reference: [`../projects/02-ecs-platform/`](../projects/02-ecs-platform/)
