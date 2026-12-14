# Day 25 — VPC Architecture

| Field | Value |
|---|---|
| **Day** | 25 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–24; AWS sandbox account; AWS credentials configured (`aws sts get-caller-identity`). |
| **Cost** | VPC/subnets/routes/IGW are free; **NAT gateways cost ~$0.045/hr each + data**. Destroy after practice. |
| **Working dir** | `projects/02-ecs-platform` (`network.tf`), or the `terraform-aws-modules/vpc` pattern |

## 1. Learning objectives

By the end you can:
1. Design a multi-AZ VPC: CIDR, public/private subnets, IGW, route tables.
2. Explain why private subnets need a NAT (or VPC endpoints) for egress.
3. Use `cidrsubnet` to carve subnets deterministically.
4. Predict the plan and cost of a VPC build.

## 2. Concept

### VPC building blocks

| Resource | Purpose |
|---|---|
| `aws_vpc` | the network (CIDR block) |
| `aws_subnet` | AZ-scoped segment (public or private) |
| `aws_internet_gateway` | egress/ingress to the internet for public subnets |
| `aws_route_table` + routes | where traffic goes (0.0.0.0/0 → IGW or NAT) |
| `aws_nat_gateway` | **paid** egress for private subnets (needs an EIP) |
| `aws_eip` | static IP for NAT |
| route table associations | bind subnets to route tables |

### CIDR carving with `cidrsubnet`

```hcl
variable "vpc_cidr" { default = "10.30.0.0/16" }

locals {
  azs            = slice(data.aws_availability_zones.available.names, 0, 3)
  private_subnets = [for i in range(3) : cidrsubnet(var.vpc_cidr, 4, i)]     # /20s 0,1,2
  public_subnets  = [for i in range(3) : cidrsubnet(var.vpc_cidr, 4, i + 8)] # /20s 8,9,10
}
```

- `cidrsubnet(prefix, newbits, netnum)` splits a /16 into /20s (borrow 4 bits).
- Using separate `netnum` ranges for public vs private avoids overlap and is easy to read.
- The repo's `projects/03-eks-platform/main.tf` uses exactly this (`i` and `i + 8`).

### The subnet model

```
VPC 10.30.0.0/16
├── public-az-a  10.30.0.0/20   → RT-public  → 0.0.0.0/0 → IGW
├── public-az-b  10.30.16.0/20  → RT-public  → IGW
├── public-az-c  10.30.32.0/20  → RT-public  → IGW
├── private-az-a 10.30.128.0/20 → RT-private → 0.0.0.0/0 → NAT-a
├── private-az-b 10.30.144.0/20 → RT-private → NAT-b
└── private-az-c 10.30.160.0/20 → RT-private → NAT-c
```

Apps (ECS/EKS/RDS) live in **private** subnets; only the ALB lives in **public** (or use private ALB + VPC endpoints). NAT provides outbound-only internet for private subnets.

### Managed module vs hand-rolled

The repo uses `terraform-aws-modules/vpc/aws ~> 6.0` in `projects/02` and `03` — battle-tested, handles route tables, NAT, tags. Hand-rolling is instructive but error-prone. Learn both: read the module, understand what it creates.

### Multi-AZ by default (correctness rule)

- At least **2 AZs**, ideally 3, for subnets/ALB/ASG. Single-AZ = single point of failure.
- RDS multi-AZ for prod (Day 33). EKS node groups span AZs (Day 39).

### Common misconceptions

- **"Private subnets can reach the internet without NAT."** No — they need a NAT (paid) or VPC endpoints for AWS APIs.
- **"One NAT gateway for all AZs is HA."** A single NAT is a SPOF and AZ-bound; prod uses one per AZ (cost ↑).
- **"IGW is attached to subnets."** IGW attaches to the **VPC**; subnets are public via route tables → IGW.

## 3. Hands-on build

Read `projects/02-ecs-platform/network.tf` and `projects/03-eks-platform/main.tf` (VPC module call). Then build a minimal VPC in `labs/04-vpc/` (create it):

```hcl
data "aws_availability_zones" "available" { state = "available" }

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "lab-vpc"
  cidr = "10.40.0.0/16"

  azs             = local.azs
  private_subnets = ["10.40.1.0/24", "10.40.2.0/24"]
  public_subnets  = ["10.40.101.0/24", "10.40.102.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true   # cost-saving for a lab only

  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Project = "lab", Environment = "dev", ManagedBy = "Terraform" }
}

output "vpc_id"        { value = module.vpc.vpc_id }
output "private_subnets" { value = module.vpc.private_subnets }
```

```bash
cd labs/04-vpc
terraform init -backend=false
terraform validate
terraform plan        # review: 2 NAT? single_nat=true → 1 NAT + 1 EIP
```

**Predict:** VPC, 4 subnets, IGW, 2 route tables (+associations), 1 NAT, 1 EIP. Cost: ~$0.045/hr for the single NAT.

## 4. Real-time task

**Task:** Justify NAT count for prod vs dev.
1. Plan with `single_nat_gateway = true` (dev): 1 NAT.
2. Plan with `single_nat_gateway = false` and 2 AZs (prod): 2 NATs.
3. Estimate monthly cost delta (NAT ~ $0.045/hr ≈ $32/mo each + data).
4. Document which you'd choose for each env and why.

Acceptance: a written trade-off (HA vs cost) and the exact resource count from each plan.

## 5. Mini-project

Deploy the `labs/04-vpc` VPC in a sandbox, verify with:

```bash
aws ec2 describe-vpcs --filters Name=tag:Name,Values=lab-vpc --query 'Vpcs[0].VpcId' --output text
aws ec2 describe-subnets --filters Name=vpc-id,Values=<vpc> --query 'Subnets[*].[CidrBlock,AvailabilityZone]' --output table
aws ec2 describe-nat-gateways --filter Name=vpc-id,Values=<vpc> --query 'NatGateways[*].State'
```

Then `terraform destroy` and confirm NAT/IGW/subnets are gone (NAT/EIP keep billing until deleted).

## 6. Break/fix lab

**Fault:** overlap VPC CIDR with an existing peered/connected network (or two subnets with the same CIDR).

**Symptom:** `CIDR block ... overlaps with existing` / subnet overlap error, or peering fails.

**Diagnosis:** `aws ec2 describe-vpcs --query 'Vpcs[*].CidrBlock'`; check `cidrsubnet` math.

**Root cause:** reusing/inadvertently colliding address space.

**Fix:** choose a non-overlapping /16 per VPC (plan an IP allocation map), re-apply into a fresh VPC.

## 7. Plan reasoning

Predict: number of subnets = 2×AZ; one route table per public/private "tier" + associations; NAT count = 1 (single) or = AZs; EIP count = NAT count. Then run `plan` and count. If you add a third AZ, predict +2 subnets, +routes, and possibly +NAT.

## 8. Production notes

- **Multi-AZ**: ≥2 AZs, NAT per AZ for prod HA; single NAT only for cost-sensitive non-prod.
- **Private by default**: workloads in private subnets; expose only the ALB.
- **Cost**: NAT gateways are the biggest hidden VPC cost (~$32+/mo each + data). Destroy labs.
- **IP planning**: reserve non-overlapping /16s per VPC/account/region for future peering/TGW.
- **DNS**: enable DNS hostnames/support for RDS/ECS/EKS service discovery.

## 9. Interview practice (answer aloud)

1. **Q:** Public vs private subnet?
   **A:** Public routes 0.0.0.0/0 to an IGW; private routes to a NAT (or uses endpoints) for outbound-only internet.
2. **Q:** Why multiple AZs?
   **A:** Remove single points of failure; ALB/ASG/RDS/EKS spread across AZs so one AZ failure doesn't take the app down.
3. **Q:** How do you carve subnets?
   **A:** `cidrsubnet(vpc_cidr, newbits, netnum)`; use disjoint netnum ranges for public/private.
4. **Q:** NAT cost and HA trade-off?
   **A:** NAT is ~$0.045/hr + data; one NAT is cheap but a SPOF/AZ-bound; prod uses one per AZ for HA.
5. **Q (scenario):** Production app in private subnets can't reach the internet. Diagnose?
   **A:** Check route table → NAT, NAT in a public subnet, EIP attached, SG/NACL egress, and that DNS is enabled; verify with flow logs/reachability analyzer.

## 10. Exit criteria & self-assessment

- [ ] Built/read a multi-AZ VPC (public+private).
- [ ] Explained IGW vs NAT and paid resources.
- [ ] Carved subnets with `cidrsubnet`.
- [ ] Verified and destroyed cloud resources (cost control).

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 24](./day-24-import.md) · Next: [Day 26 — NAT and VPC Endpoints](./day-26-nat-and-endpoints.md)
- Reference: [`../projects/03-eks-platform/main.tf`](../projects/03-eks-platform/main.tf)
