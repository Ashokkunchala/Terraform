# Day 29 — EC2

| Field | Value |
|---|---|
| **Day** | 29 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 25–28; AWS sandbox. |
| **Cost** | Instances bill **per minute/second**; EBS volumes bill while allocated. Destroy after practice. |
| **Working dir** | `labs/04-ec2` (create) |

## 1. Learning objectives

By the end you can:
1. Launch EC2 instances with IAM instance profile, user_data, and tags.
2. Reference an AMI via a data source instead of hardcoding IDs.
3. Build a launch template for use with Auto Scaling (Day 31).
4. Explain instance lifecycle and how to avoid accidental replacement.

## 2. Concept

### EC2 resource essentials

```hcl
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

resource "aws_instance" "app" {
  ami           = data.aws_ami.al2023.id
  instance_type = "t3.micro"
  subnet_id     = module.vpc.private_subnets[0]
  vpc_security_group_ids = [aws_security_group.app.id]

  iam_instance_profile = aws_iam_instance_profile.app.name
  user_data            = file("${path.module}/user_data.sh")

  tags = { Name = "app", Environment = "dev" }
}
```

### IAM instance profile (role → instance)

```hcl
resource "aws_iam_instance_profile" "app" {
  name = "app-profile"
  role = aws_iam_role.app.name   # role from Day 28
}
```

Instances get **temporary** credentials from the instance metadata service (IMDSv2). Never bake long-lived keys into user_data.

### AMI as data source (misconception #1)

Hardcoding `ami = "ami-0abc..."` breaks across regions/accounts and goes stale. Use `data "aws_ami"` with `most_recent` + filters. Trap: `most_recent` means a new AMI can **replace** instances if the argument changes identity — for stable fleets, pin AMI via a variable/SSM parameter and update deliberately.

### Launch template (for ASG)

```hcl
resource "aws_launch_template" "app" {
  name_prefix   = "app-"
  image_id      = data.aws_ami.al2023.id
  instance_type = "t3.micro"

  iam_instance_profile { name = aws_iam_instance_profile.app.name }

  network_interfaces {
    associate_public_ip_address = false
    security_groups             = [aws_security_group.app.id]
  }

  user_data = base64encode(file("${path.module}/user_data.sh"))
  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "app" }
  }
}
```

Day 31 uses this template with an ASG.

### IMDSv2 (security hardening)

```hcl
metadata_options {
  http_endpoint               = "enabled"
  http_tokens                 = "required"   # force IMDSv2
  http_put_response_hop_limit = 1
}
```

`http_tokens = "required"` mitigates SSRF-based credential theft.

### Common misconceptions

- **"Changing instance_type recreates the instance."** Actually `instance_type` is updatable in place (stop/start) for most types; but `ami`, `subnet_id`, `key_name`, `user_data` (without `user_data_replace_on_change=false`) can force replacement.
- **"User data runs on every boot."** By default it runs on first launch (cloud-init); changing `user_data` may replace unless you manage it carefully.
- **"Public IP is fine for a private app."** Prefer private subnet + SSM Session Manager; no inbound SSH.

## 3. Hands-on build

Create `labs/04-ec2/` referencing the VPC from Day 25 (or its own mini VPC). Add a `user_data.sh`:

```bash
#!/bin/bash
set -euo pipefail
dnf install -y httpd
echo "hello from $(hostname)" > /var/www/html/index.html
systemctl enable --now httpd
```

```bash
cd labs/04-ec2
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** AMI/data read (`<=`), instance create (`+`), instance profile. The instance is in a private subnet (no public IP). Instance type `t3.micro` for dev.

## 4. Real-time task

**Task:** Access a private instance without SSH.
1. Attach an IAM role with `AmazonSSMManagedInstanceCore`.
2. Launch the instance in a private subnet with SSM (requires internet egress via NAT or SSM interface endpoints).
3. Use `aws ssm start-session --target <instance-id>` to get a shell — no inbound ports.

Acceptance: SSM session works; no port 22 open; you can explain the endpoint/NAT requirement.

## 5. Mini-project

Build a launch template + a single instance from it:
- Reference the AMI via data source.
- Attach the instance profile, IMDSv2 required, private subnet.
- Tag everything.
- Apply, verify with `aws ec2 describe-instances --filters Name=tag:Name,Values=app`, then destroy.

Deliverable: instance healthy, SSM-reachable, destroyed cleanly.

## 6. Break/fix lab

**Fault:** put the instance in a **private** subnet but forget the NAT/SSM endpoints, then try SSM.

**Symptom:** instance shows in SSM as "not connected" / `TargetNotConnected`.

**Diagnosis:** `aws ssm describe-instance-information` shows not-connected; check route table → NAT and SG egress (443 to SSM endpoints).

**Root cause:** no egress path to SSM endpoints.

**Fix:** add NAT or SSM interface endpoints (ssm, ssmmessages, ec2messages) + SG 443 egress; re-register.

## 7. Plan reasoning

Predict: AMI data source read at plan; instance create; instance profile create. Changing `instance_type` → in-place (stop/start) `~`. Changing `subnet_id` → replacement `-/+`. Changing `ami` → replacement. Write these, then verify at least the subnet one (dry-run) — remember replacement destroys the instance.

## 8. Production notes

- **No public IPs / no SSH** for private workloads; use SSM Session Manager.
- **IMDSv2 required**; restrict hop limit.
- **IAM instance profile** with least privilege (Day 28).
- **Cost**: instances + EBS bill while running; use Spot for batch, right-size; destroy labs.
- **Patching**: use SSM Patch Manager + golden AMIs, not manual SSH.

## 9. Interview practice (answer aloud)

1. **Q:** How do you avoid hardcoding AMIs?
   **A:** Use a `data "aws_ami"` with `most_recent` and filters, or a pinned SSM parameter for stable fleets.
2. **Q:** Which EC2 attributes force replacement?
   **A:** `ami`, `subnet_id`, `key_name`, and `user_data` (unless configured otherwise) — inspect the `-/+` and use a launch template/ASG for immutability.
3. **Q:** How do instances get AWS credentials securely?
   **A:** An IAM instance profile + IMDSv2 (temporary credentials), never baked-in keys.
4. **Q:** How do you access a private instance without SSH?
   **A:** SSM Session Manager via an instance role and egress (NAT or SSM endpoints); no inbound ports.
5. **Q (scenario):** An instance is replaced after a small change. Cause?
   **A:** A force-new attribute changed (AMI, subnet, user_data). Identify it in the plan and use `lifecycle`/launch templates to control replacement intentionally.

## 10. Exit criteria & self-assessment

- [ ] Launched an instance with profile + user_data + tags.
- [ ] Used an AMI data source.
- [ ] Used SSM to access a private instance.
- [ ] Predicted replacement attributes.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 28](./day-28-iam.md) · Next: [Day 30 — Application Load Balancer](./day-30-alb.md)
- Reference: [`../projects/02-ecs-platform/`](../projects/02-ecs-platform/)
