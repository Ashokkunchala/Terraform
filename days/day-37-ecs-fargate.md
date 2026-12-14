# Day 37 — ECS / Fargate

| Field | Value |
|---|---|
| **Day** | 37 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 25–36; AWS sandbox; Docker (optional). |
| **Cost** | Fargate bills per vCPU/GB-hour of running tasks; ALB/NAT also bill. Destroy after practice. |
| **Working dir** | `projects/02-ecs-platform` (`ecs.tf`, `modules/ecs`) |

## 1. Learning objectives

By the end you can:
1. Build an ECS cluster, task definition, and Fargate service behind an ALB.
2. Distinguish the **task execution role** from the **task role**.
3. Configure logging (awslogs), env vars, secrets, and health checks.
4. Explain desired count, deployment circuit breaker, and rollback.

## 2. Concept

### Fargate architecture

```
ECR image → Task Definition (cpu/mem, container, env, secrets, logs)
                 │
           ECS Service (desired count, ALB target group, rolling deploy)
                 │
          Fargate tasks in private subnets  ──► ALB (public)
```

### Task definition

```hcl
resource "aws_ecs_task_definition" "app" {
  family                   = "app"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([{
    name  = "app"
    image = "${aws_ecr_repository.app.repository_url}:1.0.0"
    portMappings = [{ containerPort = 8080, protocol = "tcp" }]
    environment = [{ name = "LOG_LEVEL", value = "INFO" }]
    secrets = [{
      name      = "DB_PASSWORD"
      valueFrom = aws_secretsmanager_secret.db.arn
    }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = "/ecs/app"
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "app"
      }
    }
  }])
}
```

### Service (with ALB + circuit breaker)

```hcl
resource "aws_ecs_service" "app" {
  name            = "app"
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = module.vpc.private_subnets
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = 8080
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  depends_on = [aws_lb_listener.https]
}
```

### Execution role vs task role (misconception #1)

- **Execution role**: used by the ECS **agent** to pull the image from ECR, write logs, and fetch secrets (`secretsmanager:GetSecretValue`). ECS-managed, not your app's identity.
- **Task role**: the **application's** IAM identity (e.g., S3/DynamoDB access). Least-privilege for the app.

Confusing these is the #1 ECS troubleshooting error ("can't pull image" / "no logs" → execution role; "app can't read S3" → task role).

### Fargate network requirements (misconception #2)

`awsvpc` mode: tasks in private subnets need NAT or endpoints to pull from ECR and reach Secrets Manager/CloudWatch. `assign_public_ip = false` + private subnets requires egress (NAT/endpoints). Missing egress → image pull failure.

### Deployment safety

- **Circuit breaker + rollback** → a failing deployment auto-rolls back to the previous task definition.
- **Health checks** (ALB) gate traffic; a task is only healthy when `/healthz` returns 200.
- **Desired count ≥ 2** across AZs for availability.

## 3. Hands-on build

Read `projects/02-ecs-platform/ecs.tf` and `modules/ecs/main.tf`. Plan the project (review only):

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** cluster `+1`, task def `+1`, service `+1` (2 tasks), log group `+1`, execution/task roles, ALB target group attachment via service. Highest cost items: Fargate tasks + ALB + NAT + RDS.

## 4. Real-time task

**Task:** Deploy and observe a rolling update.
1. Apply in a sandbox with image `1.0.0`.
2. Push `2.0.0`; update the task definition image to `2.0.0`.
3. `terraform apply` triggers a rolling deployment; watch `aws ecs describe-services --cluster <c> --services app --query 'services[0].deployments'`.
4. Confirm healthy new tasks and that old ones drain.

Acceptance: service stabilizes at desired count with the new revision; circuit breaker configured.

## 5. Mini-project

Add autoscaling to the ECS service:
- `aws_appautoscaling_target` (min 2, max 6) on `ecs:service:DesiredCount`.
- `aws_appautoscaling_policy` target tracking on `ECSServiceAverageCPUUtilization` = 60.
- Load test and observe task count rise.

Deliverable: scaling policy + observed scale-out, then destroy.

## 6. Break-fix lab

**Fault:** the task execution role lacks `secretsmanager:GetSecretValue` (secret referenced in `secrets`).

**Symptom:** tasks stop with `ResourceInitializationError: unable to pull secrets or registry auth`.

**Diagnosis:** service events show secret retrieval failure; inspect the execution role policy.

**Root cause:** execution role can't read the secret.

**Fix:** grant `secretsmanager:GetSecretValue` on that secret ARN to the **execution** role; redeploy.

## 7. Plan reasoning

Predict: changing the image tag in the task definition creates a **new task definition revision** and the service performs a rolling deployment (not a resource replacement). Changing `cpu`/`memory` also creates a new revision (Fargate requires task-level values). Changing subnets/SG updates the service in place. Write and verify with plan.

## 8. Production notes

- **Circuit breaker + rollback** always on.
- **desired_count ≥ 2**, private subnets, ALB in public.
- **Execution vs task roles** separated and least-privilege.
- **Logs to CloudWatch** with retention; secrets via Secrets Manager (not env plaintext).
- **Cost**: Fargate per vCPU/GB-hour; right-size cpu/memory; consider Spot (Fargate Spot) for non-critical.

## 9. Interview practice (answer aloud)

1. **Q:** Execution role vs task role?
   **A:** Execution role lets the ECS agent pull images/log/fetch secrets; task role is the app's runtime identity for AWS API access.
2. **Q:** Why do Fargate tasks fail to start in private subnets?
   **A:** No egress to ECR/Secrets/Logs — need NAT or VPC endpoints, and the execution role permissions.
3. **Q:** How does a rolling deploy work in ECS?
   **A:** A new task definition revision triggers the service to start new tasks, wait for health, then drain/stop old ones; circuit breaker rolls back on failure.
4. **Q:** How do you pass secrets to a container?
   **A:** `secrets` in the container definition referencing Secrets Manager/SSM, with the execution role allowed to read them.
5. **Q (scenario):** New deploy never becomes healthy and traffic stays on old tasks. Cause?
   **A:** Failing health check or image/secret/egress issue; circuit breaker rolled back. Inspect service events + task logs + target health.

## 10. Exit criteria & self-assessment

- [ ] Built cluster + task def + Fargate service behind ALB.
- [ ] Distinguished execution vs task role.
- [ ] Configured logs/secrets/health checks.
- [ ] Observed a rolling deploy/circuit breaker.
- [ ] Destroyed resources.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 36](./day-36-ecr.md) · Next: [Day 38 — ECS Operations](./day-38-ecs-operations.md)
- Reference: [`../projects/02-ecs-platform/ecs.tf`](../projects/02-ecs-platform/ecs.tf)
