# Day 40 — EKS Production

| Field | Value |
|---|---|
| **Day** | 40 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Day 39; AWS sandbox; `kubectl`, `helm`. |
| **Cost** | EKS control plane + nodes + ALB(s) + NAT. Highest-cost lab — destroy promptly. |
| **Working dir** | `projects/03-eks-platform` |

## 1. Learning objectives

By the end you can:
1. Install the AWS Load Balancer Controller (and IRSA via Pod Identity).
2. Expose a workload through an Ingress → ALB with proper IAM.
3. Discuss production concerns: upgrades, nodegroups, logging, autoscaling, and least-privilege access.
4. Explain the broad-IAM ALB controller exception and how to scope it.

## 2. Concept

### AWS Load Balancer Controller with Pod Identity

The repo (`projects/03-eks-platform/iam.tf` + `providers.tf`) creates the ALB controller IAM policy (from the AWS-published JSON), a role, and a Pod Identity association, then installs the controller via `helm_release` with a `values` file.

```hcl
resource "aws_iam_policy" "alb_controller" {
  name   = "AWSLoadBalancerControllerIAMPolicy"
  policy = file("${path.module}/iam/alb-controller-policy.json")
}

resource "aws_iam_role" "alb_controller" {
  name               = "aws-load-balancer-controller"
  assume_role_policy = data.aws_iam_policy_document.pod_identity.json
}

resource "aws_iam_role_policy_attachment" "alb_controller" {
  role       = aws_iam_role.alb_controller.name
  policy_arn = aws_iam_policy.alb_controller.arn
}

resource "aws_eks_pod_identity_association" "alb_controller" {
  cluster_name    = module.eks.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.alb_controller.arn
}
```

```hcl
resource "helm_release" "alb_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  namespace  = "kube-system"
  values     = [file("${path.module}/kubernetes/alb-controller-values.yaml")]
}
```

### Pod Identity vs IRSA (misconception #1)

- **IRSA** (IAM Roles for Service Accounts): OIDC provider + role trust on the SA annotation.
- **Pod Identity** (newer): agent on nodes + `aws_eks_pod_identity_association` — simpler, no OIDC trust edits.
Both are valid; the repo uses **Pod Identity** (with the `eks-pod-identity-agent` add-on). Don't mix assumptions.

### Ingress → ALB

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app
  annotations:
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/certificate-arn: <acm-arn>
spec:
  rules:
    - host: app.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: app
                port:
                  number: 80
```

The controller reconciles Ingress → real ALB + target groups + listeners.

### Broad-IAM exception (be honest in interviews)

The **AWS-published** ALB controller policy is broad (it must manage ELB/NLB, target groups, SG rules on your behalf). This is an accepted exception, but you should:
- Restrict via **Pod Identity scoped to the controller's SA/namespace**.
- Scope `Resource` where the AWS policy allows; use condition keys for tags/contexts.
- Understand why it's broad (dynamic load balancer lifecycle).

### Production concerns

| Concern | Approach |
|---|---|
| Upgrades | managed node group version + surge; test in non-prod |
| Autoscaling | Cluster Autoscaler/Karpenter + HPA |
| Logging/observability | control-plane logs to CloudWatch; Container Insights; alarms |
| Access | access entries least-privilege; no creator-admin in prod |
| Networking | private endpoint; SG policies; endpoint policies |
| Cost | right-size nodes; Spot; scale down; destroy labs |

### Common misconceptions

- **"Ingress is a load balancer by itself."** Ingress is a spec; the controller provisions the ALB.
- **"Broad IAM is fine."** It's an accepted exception — scope it and document the trade-off.
- **"Cluster creator admin is safe for prod."** No — use scoped access entries.

## 3. Hands-on build

Review `iam.tf`, `providers.tf`, `kubernetes/alb-controller-values.yaml`:

```bash
cd projects/03-eks-platform
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** IAM policy/role/attachment + Pod Identity association, `helm_release` (controller), plus the cluster from Day 39. Highest cost: EKS + nodes + ALB + NAT.

## 4. Real-time task

**Task (sandbox):** Ingress to a real ALB.
1. Apply cluster + controller.
2. Deploy `web` (nginx) and apply the Ingress above.
3. `kubectl get ingress` → ADDRESS is an ALB DNS name.
4. `curl http://<alb-dns>` → nginx page.
5. `aws elbv2 describe-load-balancers` → confirm controller-created ALB.
6. Destroy cluster (destroys ALB via controller finalizer; verify `aws elbv2 describe-load-balancers` is empty).

Acceptance: Ingress ADDRESS populated, curl succeeds, clean teardown.

## 5. Mini-project

Harden the cluster for a "production-like" profile:
- Private endpoint, least-privilege access entry for a CI role.
- Control-plane logging enabled (`enabled_cluster_log_types`).
- Node group across ≥3 AZs, `max_size` sane.
- Document decisions + cost in `docs/eks-prod.md`.

Deliverable: code changes + rationale (no need to run at scale).

## 6. Break-fix lab

**Fault:** Ingress never provisions an ALB; controller logs `AccessDenied` on `elasticloadbalancing:*`.

**Symptom:** `kubectl describe ingress` shows no ADDRESS; controller pods log IAM errors.

**Diagnosis:** `kubectl logs -n kube-system deploy/aws-load-balancer-controller`; verify Pod Identity association and role trust; confirm the SA name/namespace match the association.

**Root cause:** SA↔role association mismatch or missing policy attachment.

**Fix:** align `namespace`/`service_account` with the controller SA; re-attach the AWS policy; restart controller.

## 7. Plan reasoning

Predict: changing the ALB controller values file updates the `helm_release` in place (or replace if immutable fields). Changing `kubernetes_version` upgrades the cluster (control plane then nodes). Changing node instance types replaces the managed node group (rolling). Write predictions.

## 8. Production notes

- **Pod Identity/IRSA** scoped to SA; document the ALB broad-policy exception.
- **Private endpoint**, scoped access entries, control-plane logging.
- **Autoscaling (Karpenter/CA + HPA)**, multi-AZ node groups, Spot for non-critical.
- **Upgrades** tested in non-prod; surge/max-unavailable tuned.
- **Cost** the #1 risk — destroy labs; budgets/alerts.

## 9. Interview practice (answer aloud)

1. **Q:** IRSA vs Pod Identity?
   **A:** IRSA uses OIDC-trusted SA annotations; Pod Identity uses the node agent + association resource — simpler, no OIDC trust edits.
2. **Q:** Why is the ALB controller IAM policy broad?
   **A:** It must dynamically create/manage load balancers, target groups, and SG rules; scope by SA/namespace and document the exception.
3. **Q:** How does an Ingress become an ALB?
   **A:** The AWS Load Balancer Controller watches Ingress, calls ELB APIs, and provisions ALB/listeners/target groups.
4. **Q:** How do you secure EKS access in prod?
   **A:** Private endpoint, access entries scoped to specific IAM roles with least-privilege policies, no creator-admin.
5. **Q (scenario):** Ingress stuck with no ADDRESS after install. First checks?
   **A:** Controller logs (IAM AccessDenied), Pod Identity association/SA match, policy attached, and webhook/add-on health.

## 10. Exit criteria & self-assessment

- [ ] Installed ALB controller via Pod Identity.
- [ ] Exposed a workload via Ingress → ALB.
- [ ] Explained broad-IAM exception and IRSA vs Pod Identity.
- [ ] Documented production hardening.
- [ ] Destroyed the cluster.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 39](./day-39-eks-foundations.md) · Next: [Day 41 — CI/CD](./day-41-ci-cd.md)
- Reference: [`../projects/03-eks-platform/`](../projects/03-eks-platform/)
