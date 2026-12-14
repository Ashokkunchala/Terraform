# Day 60 — Capstone 3 + Interview Bootcamp

| Field | Value |
|---|---|
| **Day** | 60 / 60 |
| **Level** | L5 — Capstone + Interview |
| **Time** | 90–120 min |
| **Prerequisites** | Days 01–59. |
| **Cost** | EKS is the most expensive — destroy promptly; use dev sizing; consider plan-only for the EKS capstone. |
| **Working dir** | `projects/03-eks-platform` + bootcamp notes |

## 1. Learning objectives

1. Ship the **EKS platform** (cluster, managed nodes, ALB controller, Ingress) or document it plan-only with a cost/ops rationale.
2. Consolidate the 60-day curriculum into a **structured interview answer set**.
3. Run a **mock interview** (whiteboard/star) across core domains.
4. Produce a personal study plan for the gaps you found.

## 2. Concept — the EKS capstone

```
Route 53 → ALB (created by Ingress) → Service → Pods (private subnets)
EKS control plane (private/public endpoint) + managed node group (multi-AZ)
Add-ons: vpc-cni, coredns, kube-proxy, pod-identity-agent
ALB controller via Pod Identity (broad IAM exception documented)
```

Reference: `projects/03-eks-platform/` (`main.tf`, `iam.tf`, `providers.tf`, `kubernetes/*`).

### Controls to prove
- **Managed node group** multi-AZ, private subnets.
- **Pod Identity** for ALB controller; document the broad AWS policy exception.
- **Ingress → ALB** with ACM TLS.
- **Access**: scoped entries (not creator-admin in prod).
- **Cost**: fixed control plane + nodes + ALB + NAT; **destroy**.

## 3. Capstone 3 build (or plan-only)

```bash
cd projects/03-eks-platform
terraform init -backend=false
terraform validate
terraform plan        # review cluster, nodes, addons, IAM, helm
```

If applying (disposable account):
```bash
terraform apply -auto-approve
aws eks update-kubeconfig --name <cluster>
kubectl get nodes
kubectl get pods -n kube-system
# deploy sample + ingress, verify ALB, then:
terraform destroy
```

**Predict:** EKS + managed ASG (2 nodes) + add-ons + IAM + helm release + (Ingress-created) ALB. Cost: control plane fixed + nodes + ALB + NAT.

Deliverable: `projects/03-eks-platform/README.md` — architecture, IAM model (incl. exception), upgrade/ops notes, cost + teardown.

## 4. Real-time task — mock interview drill

Pick 5 areas; answer each in 60–90s, then self-grade:
1. **State**: remote state, locking, drift.
2. **Modules**: composition, versioning, cycles.
3. **Security**: least-privilege, secrets, private origins.
4. **CI/CD**: plan/apply, OIDC, approvals, locking.
5. **Containers**: ECS vs EKS, execution vs task role, Pod Identity.

Record answers; mark where you hesitated.

## 5. Interview bootcamp — consolidated Q&A

### Foundations
- **Q:** What is Terraform state and why care? **A:** Maps config↔real resources; enables plan diffs, dependency graph, and safe updates. Never share/edit by hand.
- **Q:** `count` vs `for_each`? **A:** `count` = index-based (fragile on reorder); `for_each` = key-based (stable, preferred for sets/maps).
- **Q:** locals vs variables vs outputs? **A:** variables = inputs; locals = computed internal; outputs = exported results.
- **Q:** `terraform plan` vs `apply`? **A:** plan previews (refresh+diff), apply executes to reach desired state.

### State & backends
- **Q:** Why remote state + lock? **A:** Shared source of truth + prevents concurrent writes (S3+DynamoDB/use_lockfile).
- **Q:** How to detect drift? **A:** `plan -detailed-exitcode` (exit 2 = changes).
- **Q:** How to move a resource? **A:** `moved{}` block or `state mv`; import unmanaged via `import`/`import{}` block.

### Modules
- **Q:** Module best practices? **A:** typed/validated vars, outputs, pinned providers, README/examples/tests, small cohesive scope, tagged releases.
- **Q:** Cycle fix? **A:** Invert dependency, split state, pass outputs one direction.

### Providers
- **Q:** Aliases for? **A:** Multi-region/global (CloudFront ACM us-east-1) and multi-account (`assume_role`).
- **Q:** Why pin providers + lock file? **A:** Reproducible builds; avoid surprise breaking upgrades.

### Security
- **Q:** How to avoid secrets in state? **A:** Secrets Manager/SSM references + execution-role fetch; mark `sensitive`; never plaintext in code.
- **Q:** Least privilege IAM in IaC? **A:** Scoped actions/resources; document broad exceptions (ALB controller); no `*:*`.
- **Q:** Private S3 site? **A:** OAC + bucket policy scoped to distribution; public access blocked.

### CI/CD
- **Q:** Pipeline? **A:** fmt → lint → validate → plan (PR) → approval → apply; OIDC, concurrency + backend lock.
- **Q:** OIDC benefit? **A:** No static keys; short-lived creds scoped to repo/branch/env.

### Containers
- **Q:** ECS vs EKS? **A:** ECS = simpler AWS-native orchestrator; EKS = Kubernetes control/portability, higher cost/ops.
- **Q:** Execution vs task role? **A:** Execution = agent (pull/log/secret); task = app identity.
- **Q:** Pod Identity vs IRSA? **A:** Pod Identity = node agent + association; IRSA = OIDC-trusted SA annotation.

### Operations
- **Q:** Safe provider upgrade? **A:** Changelog, non-prod, `init -upgrade`, validate/plan, state backup, `moved` if needed.
- **Q:** ECS bad deploy recovery? **A:** Circuit breaker rollback or re-point to good task def; diagnose events/logs.
- **Q:** Cost control in IaC? **A:** Budgets, tags, right-size, lifecycle, one-NAT dev, destroy labs; Infracost in PRs.

## 6. Break/fix lab (interview scenario)

**Scenario:** "Prod `plan` wants to **replace** the RDS instance after a PR. What do you do?"

**Diagnosis:** read the plan — which attribute forces `-/+` (e.g., `identifier`, subnet group, storage type). Check the diff vs intent.

**Decision:** if unintended, fix the code to avoid replacement (keep identifier/attribute stable) and use `moved` for address changes; if intended, schedule a maintenance window with a snapshot, then migrate.

**Prevention:** `prevent_destroy`, review `-/+` in PRs, integration tests, plan-only gates.

## 7. Plan reasoning

For the EKS capstone, predict: cluster `+1`, ASG (2 nodes), add-ons, IAM/helm, ALB via Ingress. Changing `kubernetes_version` upgrades (control plane→nodes). Changing subnets/VPC can replace the cluster — treat as migration. Always destroy to stop the fixed control-plane cost.

## 8. Production notes — your personal top-10

Write your own top-10 operating principles (examples):
1. Remote state + locking + versioning before anything real.
2. Pin everything (providers, modules, Terraform, actions).
3. Review the plan symbols, not just success.
4. Least privilege + private by default + encrypt everywhere.
5. Modules small/cohesive; thin env roots.
6. CI: OIDC + approvals + concurrency + plan artifact.
7. Drift detection scheduled; classify before applying.
8. Backups/PITR ≠ Multi-AZ; test restores.
9. Cost guardrails (budgets/tags/Infracost/destroy labs).
10. Runbooks for lock/state/rollback.

## 9. Interview practice — full mock loop

Do a 45-min mock:
- 10 quick-fire Qs (above) — 15 min.
- 1 scenario (break/fix) — 10 min.
- 1 design (ECS vs EKS platform) — 15 min.
- Retrospective: note 3 gaps + a study plan — 5 min.

Scorecard: clarity __ / correctness __ / depth __ / trade-offs __ / communication __ = __/25.

## 10. Exit criteria & self-assessment

- [ ] EKS capstone shipped or plan-only documented with cost/ops rationale.
- [ ] Completed a mock interview loop.
- [ ] Wrote personal top-10 principles + gap study plan.
- [ ] 60-day curriculum complete.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 59](./day-59-capstone-2.md) · Index: [Day index](./README.md)
- Reference: [`../projects/03-eks-platform/`](../projects/03-eks-platform/)
