# Day 31 — Auto Scaling

| Field | Value |
|---|---|
| **Day** | 31 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 29–30; AWS sandbox. |
| **Cost** | Scales EC2 instances (billable per instance) + optional Spot; destroy after practice. |
| **Working dir** | `labs/04-asg` (create) |

## 1. Learning objectives

By the end you can:
1. Create an Auto Scaling Group from a launch template across private subnets.
2. Attach an ALB target group and configure health checks.
3. Add a target-tracking scaling policy (CPU) and understand cooldowns.
4. Explain desired/min/max and why `count` is the wrong tool for elastic capacity.

## 2. Concept

### ASG anatomy

```
Launch Template (AMI, type, profile, SG)
        │
Auto Scaling Group (min/desired/max, subnets across AZs)
        ├── attaches to ALB target group
        ├── scaling policy (target tracking CPU)
        └── instance refresh / rolling updates
```

### ASG resource

```hcl
resource "aws_autoscaling_group" "app" {
  name                = "app-asg"
  min_size            = 2
  desired_capacity    = 2
  max_size            = 6
  vpc_zone_identifier = module.vpc.private_subnets
  target_group_arns   = [aws_lb_target_group.app.arn]
  health_check_type   = "ELB"
  health_check_grace_period = 60

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  instance_refresh {
    strategy = "Rolling"
    preferences { min_healthy_percentage = 50 }
  }

  tag {
    key                 = "Name"
    value               = "app"
    propagate_at_launch = true
  }
}
```

### Target-tracking policy (CPU)

```hcl
resource "aws_autoscaling_policy" "cpu" {
  name                   = "app-cpu-target"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50.0
  }
}
```

Target tracking keeps average CPU near 50% by adding/removing instances within min/max.

### Instance refresh vs `-replace`

- **Instance refresh** rolls instances to a new launch template version with health checks and min healthy % — zero-downtime.
- `terraform apply -replace` on an ASG instance is the wrong tool; ASG owns instances.

### Common misconceptions

- **"Use `count` for N instances behind an ALB."** `count` doesn't health-replace, span AZs with failover, or autoscale. Use an ASG.
- **"ASG can exceed max."** It respects max; tune max for burst capacity.
- **"Changing desired_size in config fights the ASG."** If a scaling policy adjusts desired, Terraform will try to reset it. Manage capacity via policy and `lifecycle { ignore_changes = [desired_capacity] }` when dynamic.

## 3. Hands-on build

Create `labs/04-asg/` with the Day 29 launch template, Day 30 target group, and an ASG:

```bash
cd labs/04-asg
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** launch template `+1`, ASG `+1` (desired 2 → creates 2 instances), scaling policy `+1`, target group attachment (ASG registers instances). Cost while running.

## 4. Real-time task

**Task:** Observe scaling intent without chaos.
1. Set target CPU 50%, min 2, max 4.
2. Look at `aws autoscaling describe-policies` and CloudWatch alarms the policy creates.
3. Load test (e.g., `stress-ng` via SSM) and watch `aws autoscaling describe-auto-scaling-groups` desired rise toward max.
4. Document cooldown behavior and billable impact.

Acceptance: a scaling event (or a documented manual `set-desired-capacity` test) with the alarm state and resulting capacity.

## 5. Mini-project

ASG behind the ALB with instance refresh:
- Launch template v1 → deploy.
- Update user_data/AMI → v2.
- Trigger `aws autoscaling start-instance-refresh` and watch rolling replacement with min healthy 50%.
- Verify target health stays healthy throughout.

Deliverable: zero-downtime refresh demonstrated (or documented), then destroy.

## 6. Break/fix lab

**Fault:** ASG instances fail ELB health checks (app port mismatch) → ASG keeps replacing instances (thrash).

**Symptom:** instances cycling; `describe-scaling-activities` shows repeated `launch`/`terminate`; target group unhealthy.

**Diagnosis:** check `describe-target-health`, SG ALB→port, user_data app start, health check path.

**Root cause:** health check can't reach a healthy app → ASG replaces endlessly.

**Fix:** fix app/health check/SG; after fix, instances stabilize. Use `health_check_type = "ELB"` and a grace period.

## 7. Plan reasoning

Predict: ASG create launches `desired_capacity` instances. Changing `launch_template version` triggers instance refresh (not immediate Teraform replace of instances). Changing `min_size`/`max_size` updates the ASG in place. Changing subnets replaces the ASG (`-/+`). Write and verify with plan.

## 8. Production notes

- **Multi-AZ** `vpc_zone_identifier` (≥2 private subnets); never single-AZ.
- **ELB health checks + grace period** to avoid thrash.
- **Spot** for cost (with diversified instance types) for stateless workloads; on-demand for critical.
- **Lifecycle hooks** for graceful drain on scale-in.
- **`ignore_changes = [desired_capacity]`** when a scaling policy owns capacity.

## 9. Interview practice (answer aloud)

1. **Q:** Why an ASG instead of `count`?
   **A:** ASG provides elasticity, health-based replacement, multi-AZ spread, and rolling refresh; `count` gives static copies.
2. **Q:** How does target tracking work?
   **A:** It creates CloudWatch alarms and adjusts desired capacity to keep a metric (e.g., CPU) near a target within min/max.
3. **Q:** How do you roll out a new AMI with no downtime?
   **A:** Use an instance refresh with a min healthy percentage and health checks, or a blue/green deployment.
4. **Q:** Why might instances thrash?
   **A:** Failing health checks (app/port/SG) cause the ASG to replace them repeatedly until fixed.
5. **Q (scenario):** Terraform keeps resetting desired capacity after autoscaling. Fix?
   **A:** Let the policy own capacity and add `lifecycle { ignore_changes = [desired_capacity] }`, or manage capacity outside Terraform.

## 10. Exit criteria & self-assessment

- [ ] Built an ASG from a launch template.
- [ ] Attached it to an ALB target group.
- [ ] Configured target tracking.
- [ ] Demonstrated/documented instance refresh.
- [ ] Destroyed resources.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 30](./day-30-alb.md) · Next: [Day 32 — Production S3](./day-32-s3-production.md)
