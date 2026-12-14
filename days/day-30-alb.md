# Day 30 — Application Load Balancer (ALB)

| Field | Value |
|---|---|
| **Day** | 30 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 25–29; AWS sandbox. |
| **Cost** | ALB bills **hourly (~$0.0225/hr) + LCU usage**; public IPv4 has a small charge. Destroy after practice. |
| **Working dir** | `projects/02-ecs-platform` (`modules/alb`, `network.tf`) |

## 1. Learning objectives

By the end you can:
1. Build an internet-facing ALB across ≥2 public subnets with a target group and listener.
2. Explain target types (`instance`, `ip`, `lambda`) and health checks.
3. Wire an HTTPS listener with ACM (Day 35) and HTTP→HTTPS redirect.
4. Explain ALB's role with ECS vs EC2 vs EKS.

## 2. Concept

### ALB anatomy

```
Internet → ALB (public subnets, ≥2 AZs)
            ├── Listener :443 (TLS, ACM cert) → target group
            ├── Listener :80  → redirect to :443
            └── Target group (health check) → instances / IPs / Lambda
```

| Component | Resource |
|---|---|
| Load balancer | `aws_lb` (`load_balancer_type = "application"`) |
| Target group | `aws_lb_target_group` |
| Listener | `aws_lb_listener` |
| Listener rule (path/host routing) | `aws_lb_listener_rule` |
| Target attachment (instance/IP) | `aws_lb_target_group_attachment` |

### Minimal ALB

```hcl
resource "aws_lb" "app" {
  name               = "app-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.vpc.public_subnets
}

resource "aws_lb_target_group" "app" {
  name        = "app-tg"
  port        = 8080
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = module.vpc.vpc_id

  health_check {
    path                = "/healthz"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http_redirect" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
```

### Target types (misconception #1)

| Type | Register | Used by |
|---|---|---|
| `instance` | EC2 instance IDs | ASG (auto-registers) |
| `ip` | IP:port | ECS/Fargate, EKS (pod IPs via IP target-type) |
| `lambda` | Lambda ARN | serverless HTTP |

For ECS/EKS use `target_type = "ip"` — the orchestrator registers task/pod IPs. For EC2/ASG use `instance` and the ASG attaches them.

### Health checks matter (misconception #2)

A wrong health check path/port makes the ALB deregister healthy targets → 502/503. Always point the health check at a real endpoint (`/healthz`) with matching port/matcher. ECS task SG + ALB must allow the target port.

### Common misconceptions

- **"ALB needs only one subnet."** It requires ≥2 subnets in different AZs for availability.
- **"ALB terminates at the instance."** With `ip` target type it forwards to pod/task IPs directly.
- **"HTTPS redirect is automatic."** You must add an HTTP listener with a redirect action.

## 3. Hands-on build

Read `projects/02-ecs-platform/modules/alb/main.tf` and `network.tf`. Then plan that project **without applying**:

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan        # review ALB, TG, listeners (needs var values; use -var-file)
```

**Predict:** ALB in 2+ public subnets, 1 target group (ip), HTTP redirect listener, HTTPS listener (if cert provided), SGs. Cost: ALB hourly + LCU.

## 4. Real-time task

**Task:** Add path-based routing.
1. Add a second target group `api-tg`.
2. Add a listener rule on the HTTPS listener: if `path_pattern = ["/api/*"]` → forward to `api-tg`, priority e.g. 10.
3. Default action stays the web TG.

```hcl
resource "aws_lb_listener_rule" "api" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }
  condition {
    path_pattern { values = ["/api/*"] }
  }
}
```

Acceptance: `/api/*` routes to api-tg; everything else to web; plan shows the rule.

## 5. Mini-project

Build an ALB in front of two EC2 instances (Day 29 launch template, or two standalone instances):
- Public subnets, SG allowing 443 from internet.
- Instance SG allowing the target port from the ALB SG.
- Health check returns 200.
- Verify `aws elbv2 describe-target-health` shows `healthy`.
- Destroy to stop ALB billing.

## 6. Break/fix lab

**Fault:** health check port/path mismatched (target listens on 8080, health check uses 80 or `/`).

**Symptom:** target group shows `unhealthy`; ALB returns 502/503.

**Diagnosis:** `aws elbv2 describe-target-health --target-group-arn <arn>`; check the app logs and SG (ALB→target port).

**Root cause:** health check doesn't match the app; or SG blocks ALB→target.

**Fix:** correct health check `port`/`path`/`matcher`; ensure SG allows ALB SG on the target port; re-register.

## 7. Plan reasoning

Predict: ALB = `+1` (needs ≥2 subnets), TG = `+1`, listeners = `+2` (80/443), rule = `+1`. Changing `subnets` may replace the ALB (`-/+`) — ALB subnet change often recreates. Changing a listener's default target group is in-place. Write and verify.

## 8. Production notes

- **≥2 AZs**; ALB is a managed HA entry point — never single-AZ.
- **TLS**: use ACM cert + modern `ssl_policy`; redirect 80→443.
- **WAF**: attach AWS WAF to the ALB for public apps.
- **Access logs**: enable S3 access logs + ALB metrics/alarms (Day 46).
- **Cost**: ALB hourly + LCU; consider one ALB with path/host routing over many ALBs.

## 9. Interview practice (answer aloud)

1. **Q:** ALB target types and when to use each?
   **A:** `instance` for EC2/ASG, `ip` for ECS/EKS (task/pod IPs), `lambda` for serverless; choose based on what registers targets.
2. **Q:** Why do targets show unhealthy?
   **A:** Wrong health check path/port/matcher, app not ready, or SG/route blocking ALB→target traffic.
3. **Q:** How do you route `/api` to a different service?
   **A:** A listener rule with `path_pattern` and higher priority forwarding to the api target group.
4. **Q:** How does an ECS service register with an ALB?
   **A:** The service uses a load balancer config targeting the container port; tasks register as IP targets with the ALB's target group.
5. **Q (scenario):** After deploy, the ALB returns 503 though tasks run. Diagnose?
   **A:** Check target health (SG/port/health path), deregistration/registration delay, and that the container listens on the expected port; fix SG or health check.

## 10. Exit criteria & self-assessment

- [ ] Built/read ALB + TG + listeners.
- [ ] Explained target types.
- [ ] Added a path-based rule.
- [ ] Diagnosed unhealthy targets.
- [ ] Destroyed ALB resources (cost).

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 29](./day-29-ec2.md) · Next: [Day 31 — Auto Scaling](./day-31-auto-scaling.md)
- Reference: [`../projects/02-ecs-platform/modules/alb/main.tf`](../projects/02-ecs-platform/modules/alb/main.tf)
