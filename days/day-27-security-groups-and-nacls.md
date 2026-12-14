# Day 27 — Security Groups and NACLs

| Field | Value |
|---|---|
| **Day** | 27 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 25–26; AWS sandbox. |
| **Cost** | Security groups and NACLs are **free**. |
| **Working dir** | `labs/04-vpc` / `projects/02-ecs-platform` |

## 1. Learning objectives

By the end you can:
1. Distinguish security groups (stateful, allow-only) from NACLs (stateless, allow+deny).
2. Reference security groups by SG ID (not CIDR) for least-privilege service-to-service access.
3. Avoid the `0.0.0.0/0` on admin ports mistake.
4. Predict effective connectivity from SG + NACL + route interactions.

## 2. Concept

### Security groups (stateful)

- Attached to ENIs (instances, ALB, RDS, ECS tasks).
- **Allow-only** rules; there is no explicit deny.
- **Stateful**: return traffic is automatically allowed (no need to open ephemeral return ports).
- Rules can reference other **security group IDs** → "only the ALB can reach the app on 8080".

```hcl
resource "aws_security_group" "alb" {
  name        = "alb-sg"
  description = "Public ALB"
  vpc_id      = module.vpc.vpc_id
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "app" {
  name   = "app-sg"
  vpc_id = module.vpc.vpc_id
  ingress {
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]   # SG reference, not CIDR
  }
}
```

### NACLs (stateless, subnet-level)

- Apply to whole **subnets**; evaluated before security groups.
- **Stateless**: you must allow both directions explicitly (including ephemeral ports 1024–65535).
- Support **deny** rules (good for blocking a CIDR).
- Rules evaluated in **number order**; first match wins.

```hcl
resource "aws_network_acl_rule" "allow_https_in" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 100
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = 443
  to_port        = 443
}

resource "aws_network_acl_rule" "allow_ephemeral_out" {
  network_acl_id = aws_network_acl.private.id
  rule_number    = 100
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = 1024
  to_port        = 65535
}
```

### SG vs NACL

| | Security Group | NACL |
|---|---|---|
| Scope | ENI / resource | subnet |
| Stateful | yes | no |
| Deny rules | no | yes |
| Rule ref to SG | yes | no (CIDR only) |
| Order matters | no (all evaluated) | yes (number order) |

### Common misconceptions

- **"NACLs and SGs are redundant."** They're defence-in-depth at different layers; SG is the primary control, NACL a coarse subnet guard.
- **"SG egress is open by default is fine."** Default is allow-all egress; tighten it (e.g., only to the DB SG or endpoints).
- **"Opening SSH 22 to 0.0.0.0/0 is ok behind a password."** No — use SSM Session Manager or a bastion with restricted CIDR.

## 3. Hands-on build

Model least-privilege access in `labs/04-vpc`:

```hcl
resource "aws_security_group" "alb" {
  name   = "lab-alb-sg"
  vpc_id = module.vpc.vpc_id
  ingress {
    description = "HTTPS from internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "app" {
  name   = "lab-app-sg"
  vpc_id = module.vpc.vpc_id
  ingress {
    description     = "App port from ALB only"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }
}
```

```bash
terraform init -backend=false
terraform validate
terraform plan      # expect +2 SGs with egress defaults
```

**Predict:** two SGs; `app` ingress references `alb` by SG ID (not CIDR). Verify no `0.0.0.0/0` on app.

## 4. Real-time task

**Task:** Prove effective reachability.
1. Deploy an ALB SG (443 from internet) and app SG (8080 from ALB SG).
2. Test: from the internet the app port 8080 is **not** reachable (only ALB SG can reach it).
3. From the ALB, 8080 is allowed.
4. Document why SG-references beat CIDR fan-out.

Acceptance: reachability matches intent; app port is not publicly open.

## 5. Mini-project

In `labs/04-vpc`, add a private NACL:
- Allow inbound 443 and ephemeral 1024–65535.
- Allow outbound ephemeral + 443.
- Deny a known-bad CIDR (documented).

Then verify with `aws ec2 describe-network-acls` and a reachability test. Document that forgetting ephemeral return traffic is the #1 cause of "mysterious" timeouts.

## 6. Break/fix lab

**Fault:** add a NACL that allows inbound 443 but **not** outbound ephemeral 1024–65535.

**Symptom:** connections establish then hang; timeouts despite the SG allowing traffic.

**Diagnosis:** `aws ec2 describe-network-acls` shows missing ephemeral egress; the thought experiment: stateless NACL drops return packets.

**Root cause:** NACL is stateless; return traffic needs explicit allow.

**Fix:** allow outbound ephemeral ports; re-test.

## 7. Plan reasoning

Predict: new SG = `+1` with default allow-all egress unless you add an egress block. Adding an ingress referencing another SG creates a dependency (ALB SG must exist first). Removing `0.0.0.0/0` and replacing with an SG reference changes only the SG rule — no resource replacement. Write and verify.

## 8. Production notes

- **Least privilege**: reference SG IDs for service-to-service; keep public ingress only on the ALB.
- **No SSH/RDP from 0.0.0.0/0**; use SSM Session Manager.
- **Tighten egress** — restrict to the DB SG/endpoints instead of allow-all.
- **NACLs sparingly** — use for subnet-level deny guards; remember stateless ephemeral ports.
- **Logging**: enable VPC Flow Logs (Day 46) to validate SG/NACL behavior.

## 9. Interview practice (answer aloud)

1. **Q:** SG vs NACL?
   **A:** SG is stateful, ENI-scoped, allow-only, supports SG references; NACL is stateless, subnet-scoped, allow+deny, ordered, CIDR-only.
2. **Q:** Why reference an SG instead of a CIDR?
   **A:** Least privilege and portability — only resources in that SG can connect, regardless of IP changes.
3. **Q:** Why do NACLs need ephemeral port rules?
   **A:** They're stateless; return traffic must be explicitly allowed (1024–65535).
4. **Q:** Can you deny with a security group?
   **A:** No — SGs are allow-only; use a NACL (or an AWS WAF/network firewall) for deny.
5. **Q (scenario):** App works from one subnet but times out from another. Likely cause?
   **A:** A NACL on the failing subnet (stateless/ephemeral or wrong rule order) — compare NACLs across subnets.

## 10. Exit criteria & self-assessment

- [ ] Built SGs with SG-reference ingress.
- [ ] Explained stateful vs stateless.
- [ ] Added a NACL with ephemeral rules.
- [ ] Diagnosed a stateless NACL timeout.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 26](./day-26-nat-and-endpoints.md) · Next: [Day 28 — IAM](./day-28-iam.md)
- Reference: [`../projects/02-ecs-platform/network.tf`](../projects/02-ecs-platform/network.tf)
