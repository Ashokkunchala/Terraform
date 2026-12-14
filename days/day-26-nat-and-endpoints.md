# Day 26 — NAT and VPC Endpoints

| Field | Value |
|---|---|
| **Day** | 26 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Day 25; AWS sandbox. |
| **Cost** | NAT gateway ~$0.045/hr + data; **Interface VPC endpoints ~$0.01/hr per AZ**; Gateway endpoints (S3/DynamoDB) are **free**. Destroy labs. |
| **Working dir** | `projects/02-ecs-platform`, `labs/04-vpc` |

## 1. Learning objectives

By the end you can:
1. Explain NAT gateway vs NAT instance and when each is appropriate.
2. Use **gateway endpoints** (S3, DynamoDB) to avoid NAT data charges.
3. Use **interface endpoints** (PrivateLink) for private AWS API access.
4. Reason about the cost/security trade-off of endpoints vs NAT.

## 2. Concept

### NAT gateway (managed)

- Provides **outbound-only** internet for private subnets.
- Requires a public subnet + EIP; AZ-scoped (create one per AZ for HA).
- Bills hourly + per-GB processed.
- Managed, scalable, no patching — preferred over NAT instances.

```hcl
resource "aws_eip" "nat" { domain = "vpc" }

resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id
  tags          = { Name = "nat-${var.env}" }
  depends_on    = [aws_internet_gateway.this]
}

resource "aws_route" "private_nat" {
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this.id
}
```

### VPC endpoints (avoid NAT for AWS APIs)

| Endpoint type | Services | Cost | Use |
|---|---|---|---|
| **Gateway** | S3, DynamoDB | **free** | route AWS traffic off NAT |
| **Interface** (PrivateLink) | most services (ECR, STS, KMS, SSM, CloudWatch, Secrets Manager, …) | ~$0.01/hr per AZ + data | private access without internet |

```hcl
# Gateway endpoint (free) - S3
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
}

# Interface endpoint (paid) - ECR API
resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${var.region}.ecr.api"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = aws_subnet.private[*].id
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true
}
```

### The cost/architecture trade-off

- Pulling container images from ECR, reading secrets, and writing logs **through NAT** incurs data-processing charges and requires internet egress.
- Replacing that with interface endpoints (ECR, Secrets Manager, CloudWatch Logs, S3) removes NAT dependency and can be cheaper at scale — but many interface endpoints × AZs add hourly cost.
- **Gateway endpoints for S3/DynamoDB are free and almost always worth enabling.**

### Common misconceptions

- **"All VPC endpoints are free."** Only gateway endpoints (S3/DynamoDB). Interface endpoints bill per AZ-hour + data.
- **"NAT provides inbound access."** No — NAT is outbound-only; inbound needs an IGW/ALB or a bastion/SSM.
- **"Endpoint replaces a security group."** No — interface endpoints still use security groups and private DNS; you must allow 443 from workloads.

## 3. Hands-on build

In `labs/04-vpc`, add a free S3 gateway endpoint and inspect the route table change:

```hcl
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.private_route_table_ids
}
```

```bash
terraform init -backend=false
terraform validate
terraform plan      # expect: +1 endpoint, +1 route (pl-... prefix list) on private RT
```

**Predict:** one endpoint + one route to the S3 prefix list on each private route table; no NAT change.

## 4. Real-time task

**Task:** Remove NAT dependency for S3.
1. Baseline: private subnet reaches S3 via NAT (data charges).
2. Add the S3 gateway endpoint.
3. Verify `aws ec2 describe-route-tables` shows the `pl-<id>` route to `vpce-...` for S3.
4. Document the monthly saving rationale (no NAT data processing for S3).

Acceptance: route table shows the S3 prefix-list route; you can explain why it's free.

## 5. Mini-project

Design a "no-NAT" private subnet profile for a container app:
- Gateway endpoints: S3, DynamoDB.
- Interface endpoints: ECR (`ecr.api`, `ecr.dkr`), Secrets Manager, CloudWatch Logs, STS.
- Security group allowing 443 from the app SG to endpoint SGs.
- Document hourly cost (endpoints × AZ) vs NAT and when each wins.

Deliverable: a plan showing the endpoints and a cost comparison note.

## 6. Break/fix lab

**Fault:** add an interface endpoint but forget `private_dns_enabled = true`.

**Symptom:** the app still resolves the public endpoint and tries to egress (fails if no NAT), because private DNS isn't mapped.

**Diagnosis:** `aws ec2 describe-vpc-endpoints` shows `PrivateDnsEnabled: false`; DNS resolves to public IPs.

**Root cause:** interface endpoint didn't take over the service DNS name.

**Fix:** set `private_dns_enabled = true` (requires VPC `enable_dns_support`/`hostnames`). Re-apply, re-check resolution.

## 7. Plan reasoning

Predict: adding a gateway endpoint → +1 endpoint, +1 route per attached route table, **no NAT change**. Adding k interface endpoints across n AZs → +k endpoints, +k×n ENIs and interface-endpoint hour charges. Write both, then verify with `plan`.

## 8. Production notes

- **Enable S3/DynamoDB gateway endpoints everywhere** — free, reduces NAT data cost, keeps traffic private.
- **Prod NAT: one per AZ** for HA; single NAT only for non-prod.
- **Interface endpoints are a cost lever at scale** — many small accounts should compare endpoint hours vs NAT data.
- **Private-only workloads** (EKS/ECS) benefit most from ECR/Secrets/Logs endpoints.
- Destroy labs; NAT + interface endpoints bill hourly.

## 9. Interview practice (answer aloud)

1. **Q:** NAT gateway vs NAT instance?
   **A:** NAT gateway is managed, HA-capable (per AZ), billed hourly+data; NAT instance is self-managed, cheaper but a DIY SPOF.
2. **Q:** Gateway vs interface endpoints?
   **A:** Gateway endpoints (S3/DynamoDB) are free and modify route tables; interface endpoints (PrivateLink) are per-AZ ENIs with hourly+data cost for most other services.
3. **Q:** How do you keep workloads off the internet but able to use ECR/Secrets?
   **A:** Interface endpoints for those services (+ SG 443 rules, private DNS), removing NAT dependency.
4. **Q:** Why is a single NAT a risk?
   **A:** It's AZ-scoped; an AZ failure takes down egress for all AZs. Prod uses one per AZ.
5. **Q (scenario):** ECR image pulls fail from private subnets after NAT removal. Fix?
   **A:** Add `ecr.api` and `ecr.dkr` interface endpoints (and S3 gateway for layers), allow 443, enable private DNS; verify resolution and SG rules.

## 10. Exit criteria & self-assessment

- [ ] Explained NAT gateway behavior and cost.
- [ ] Added a free S3/DynamoDB gateway endpoint.
- [ ] Added an interface endpoint with private DNS.
- [ ] Compared endpoint vs NAT cost.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 25](./day-25-vpc-architecture.md) · Next: [Day 27 — Security Groups and NACLs](./day-27-security-groups-and-nacls.md)
