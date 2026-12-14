# Day 39 — EKS Foundations

| Field | Value |
|---|---|
| **Day** | 39 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 25–38; AWS sandbox; `kubectl` installed. |
| **Cost** | **EKS control plane ~$0.10/hr (~$73/mo) + nodes + NAT + ELB.** This is the most expensive lab — destroy promptly. |
| **Working dir** | `projects/03-eks-platform` |

## 1. Learning objectives

By the end you can:
1. Provision an EKS cluster with managed node groups and core add-ons via the maintained module.
2. Configure `kubectl` access and understand EKS access entries / aws-auth.
3. Explain managed node groups vs self-managed and Fargate profiles.
4. Predict the cost and teardown implications of an EKS lab.

## 2. Concept

### Cluster architecture

```
EKS control plane (AWS-managed, ~$0.10/hr)
   │  API endpoint (public/private)
   ├── Managed node group (EC2 ASG per AZ, in private subnets)
   ├── Add-ons: vpc-cni, coredns, kube-proxy, (pod-identity-agent)
   └── Workloads (Deployments/Pods) → Services → ALB/Ingress
```

### The module call (as in the repo)

`projects/03-eks-platform/main.tf`:

```hcl
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version   # e.g. "1.33"

  endpoint_public_access  = var.enable_public_endpoint
  endpoint_private_access = true

  enable_cluster_creator_admin_permissions = true

  addons = {
    coredns                = {}
    eks-pod-identity-agent = { before_compute = true }
    kube-proxy             = {}
    vpc-cni                = { before_compute = true }
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.node_instance_types
      min_size = 2; desired_size = 2; max_size = 4
      capacity_type = "ON_DEMAND"
    }
  }
}
```

Notes:
- **Node groups in private subnets**; control plane endpoint public/private configurable.
- **`before_compute = true`** for vpc-cni/pod-identity so nodes come up networked.
- **Managed node groups** are AWS-managed ASGs (patching/upgrades); self-managed gives full control but more ops; Fargate profiles run pods without nodes (limited use cases).

### Access management

- Historically `aws-auth` ConfigMap; modern EKS uses **access entries** (`aws_eks_access_entry` + `aws_eks_access_policy_association`).
- The repo sets `enable_cluster_creator_admin_permissions = true` and creates an access entry for the account root — broad; in production **scope access entries to specific IAM principals/roles with least privilege**.

### Configure kubectl

```bash
aws eks update-kubeconfig --name terraform-eks --region us-east-1
kubectl get nodes
kubectl get pods -A
```

### Cost reality (must internalize)

- Control plane **$0.10/hr** whether or not you use it.
- Nodes (EC2), NAT, ELB add more.
- A forgotten EKS lab can cost **$100+/month**. Always `terraform destroy` and verify the cluster is gone.

### Common misconceptions

- **"EKS is free tier friendly."** No — the control plane bills hourly regardless of usage.
- **"Nodes need public IPs."** Private subnets + NAT/endpoints are the norm.
- **"`aws-auth` is the only access mechanism."** Modern EKS access entries are the recommended approach.

## 3. Hands-on build

Plan (review only — do not apply casually):

```bash
cd projects/03-eks-platform
terraform init -backend=false
terraform validate
terraform plan      # review cluster, node group, addons, IAM
```

**Predict:** VPC (if included), EKS cluster `+1`, node group (ASG with desired 2), add-ons, IAM roles, ECR. Cost estimate: control plane + 2× t3.medium + NAT + necessary endpoints.

## 4. Real-time task

**Task (sandbox only):** Bring up the cluster and get to `Ready`.
1. `terraform apply` in a disposable account.
2. `aws eks update-kubeconfig --name <cluster>`.
3. `kubectl get nodes -o wide` → 2 Ready nodes across AZs.
4. `kubectl get pods -n kube-system` → coredns/kube-proxy/vpc-cni running.
5. **Immediately** `terraform destroy` and verify `aws eks list-clusters` no longer shows it.

Acceptance: nodes Ready; clean destroy; you can quote the hourly control-plane cost.

## 5. Mini-project

Deploy a trivial workload:
- `kubectl create deployment web --image=public.ecr.aws/nginx/nginx:latest`
- `kubectl expose deployment web --port=80 --type=ClusterIP`
- Port-forward and curl.
Then destroy the cluster (not just the deployment).

Deliverable: pods Running screenshot/log + successful cluster teardown.

## 6. Break-fix lab

**Fault:** nodes can't join the cluster (wrong subnets/SG or missing vpc-cni before compute).

**Symptom:** `kubectl get nodes` empty; node group `DEGRADED`; ASG instances failing to register.

**Diagnosis:** `aws eks describe-nodegroup ... --query 'nodegroup.health'`; node bootstrap logs; confirm private subnets have NAT/endpoints and the cluster SG allows kubelet.

**Root cause:** networking/IAM for node bootstrap missing.

**Fix:** ensure private subnet egress (NAT/endpoints), vpc-cni `before_compute`, correct node IAM role; recreate the node group.

## 7. Plan reasoning

Predict: cluster `+1`, ASG desired 2 (2 nodes), add-ons, IAM. Changing `kubernetes_version` triggers a managed upgrade (control plane then nodes — no full recreate but can cause churn). Changing `subnet_ids`/`vpc_id` can replace the cluster (`-/+`) — avoid. Write predictions.

## 8. Production notes

- **Cost discipline**: control plane bills constantly; destroy labs; use budgets/alerts.
- **Private endpoint** + no public access for production (with appropriate CI/VPN access).
- **Least-privilege access entries** instead of root/creator-admin.
- **Managed node groups** for patching; multi-AZ; right-size.
- **Add-ons managed** (vpc-cni/coredns/kube-proxy) via the module, not manual.

## 9. Interview practice (answer aloud)

1. **Q:** What is the EKS control plane cost?
   **A:** ~$0.10/hr (~$73/mo) regardless of usage; nodes/NAT/ELB are separate.
2. **Q:** Managed vs self-managed node groups?
   **A:** Managed: AWS runs the ASG, patching/upgrades; self-managed: you own the full lifecycle (more control, more ops).
3. **Q:** How does modern EKS handle access?
   **A:** EKS access entries + policy associations (least privilege) rather than relying solely on the aws-auth ConfigMap.
4. **Q:** Why do nodes fail to join?
   **A:** Wrong subnets/SG, missing NAT/endpoints, missing node IAM role, or vpc-cni not ready before nodes.
5. **Q (scenario):** You must run EKS cheaply for a demo. Approach?
   **A:** Minimal managed node group (or Fargate for small pods), single NAT, destroy promptly, set a budget alert — acknowledge the fixed control-plane cost.

## 10. Exit criteria & self-assessment

- [ ] Provisioned/planned an EKS cluster with managed nodes.
- [ ] Configured kubectl and reached Ready nodes.
- [ ] Explained managed vs self-managed vs Fargate.
- [ ] Destroyed the cluster and verified cleanup (cost).

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 38](./day-38-ecs-operations.md) · Next: [Day 40 — EKS Production](./day-40-eks-production.md)
- Reference: [`../projects/03-eks-platform/main.tf`](../projects/03-eks-platform/main.tf)
