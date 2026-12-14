# Canonical Daily Lesson Index — 60-Day Terraform Curriculum

This is the **single source of truth** for the daily track. Exactly one canonical lesson exists per day. Duplicate day numbers from earlier drafts were merged into a single combined lesson, and the stale duplicate files were removed.

- Follow the days **in order**. The concept flow is designed so each day builds on the previous one.
- Every lesson follows [`_TEMPLATE.md`](./_TEMPLATE.md) and the repository [`DAILY_LESSON_STANDARD.md`](../DAILY_LESSON_STANDARD.md).
- Levels map to [`DAILY_PRACTICE_LEVELS.md`](../DAILY_PRACTICE_LEVELS.md): **L0** setup, **L1** HCL, **L2** state/modules, **L3** cloud, **L4** production, **L5** interview/design.
- Do **not** advance until you hit the lesson exit criteria. Repeat a lesson if the self-score is below 8/10.
- **Before you operate on real infrastructure, read the [Terraform Risk Playbook](../docs/RISK_PLAYBOOK.md)** — simple-to-heavy task ladder, plan-symbol safety, guards, and interview answer frames.

## How a day works (60–90 min)

1. **Recall (5m)** — explain yesterday's topic from memory.
2. **Learn (10–15m)** — read the Concept section; write 3 key ideas.
3. **Build (20–30m)** — run the Hands-On Build exactly as written.
4. **Predict (5–10m)** — write the expected `plan` before running it.
5. **Validate (10m)** — `fmt`, `init -backend=false`, `validate`, `test`.
6. **Break/fix (10m)** — introduce the controlled fault and diagnose it.
7. **Interview (5–10m)** — answer the Q&A aloud; rehearse the [risk playbook answer frames](../docs/RISK_PLAYBOOK.md#how-to-answer-any-risk-question-in-an-interview).
8. **Log (5m)** — record evidence in [`../docs/DAILY_TRACKER.md`](../docs/DAILY_TRACKER.md).

## Week themes

| Week | Days | Theme |
|---|---|---|
| 1 | 01–06 | Foundations: IaC, CLI, HCL, providers, resources, variables |
| 2 | 07–12 | Language mastery: outputs/locals, types, expressions, for, meta-args, functions |
| 3 | 13–18 | Data, dependencies, state fundamentals, remote state, state operations |
| 4 | 19–24 | Environments, modules, module design/versioning, moved, import |
| 5 | 25–30 | AWS networking & compute: VPC, NAT/endpoints, SG/NACL, IAM, EC2, ALB |
| 6 | 31–36 | AWS data & containers: ASG, S3, RDS, Lambda, Route53/ACM, ECR |
| 7 | 37–42 | Containers/K8s & quality: ECS, ECS ops, EKS, EKS prod, CI/CD, testing |
| 8 | 43–48 | Security & operations: lint/scan, policy, cost, observability/secrets, drift, lifecycle/DR |
| 9 | 49–54 | Enterprise: workspaces, upgrades, aliases, multi-account, landing zones, private modules |
| 10 | 55–60 | Capstones & interviews: composition, troubleshooting, review, 3 capstones |

## The 60 lessons

| Day | Topic | Level | File | Companion lab / project / practical |
|---|---|---|---|---|
| 01 | Terraform Foundations (IaC & core workflow) | L0 | [day-01-foundations.md](./day-01-foundations.md) | `labs/00-local-basics` |
| 02 | CLI Workflow | L0 | [day-02-cli-workflow.md](./day-02-cli-workflow.md) | `labs/00-local-basics`, `references/terraform-command-cheatsheet.md` |
| 03 | HCL Syntax | L1 | [day-03-hcl-syntax.md](./day-03-hcl-syntax.md) | `practicals/01-variables-locals-outputs` |
| 04 | Providers | L1 | [day-04-providers.md](./day-04-providers.md) | `.terraform.lock.hcl` |
| 05 | Resources | L1 | [day-05-resources.md](./day-05-resources.md) | `labs/00-local-basics` |
| 06 | Variables | L1 | [day-06-variables.md](./day-06-variables.md) | `practicals/01-variables-locals-outputs` |
| 07 | Outputs and Locals | L1 | [day-07-outputs-and-locals.md](./day-07-outputs-and-locals.md) | `practicals/01-variables-locals-outputs` |
| 08 | Types | L1 | [day-08-types.md](./day-08-types.md) | `practicals/02-for-each-vs-count` |
| 09 | Expressions | L1 | [day-09-expressions.md](./day-09-expressions.md) | `practicals/03-conditions-and-dynamic` |
| 10 | For Expressions | L1 | [day-10-for-expressions.md](./day-10-for-expressions.md) | `practicals/02-for-each-vs-count` |
| 11 | Meta-Arguments (count / for_each) | L1 | [day-11-meta-arguments.md](./day-11-meta-arguments.md) | `practicals/02-for-each-vs-count` |
| 12 | Functions | L1 | [day-12-functions.md](./day-12-functions.md) | `practicals/03-conditions-and-dynamic` |
| 13 | Data Sources | L1 | [day-13-data-sources.md](./day-13-data-sources.md) | `labs/01-s3-static-data` |
| 14 | Dynamic Blocks | L1 | [day-14-dynamic-blocks.md](./day-14-dynamic-blocks.md) | `practicals/03-conditions-and-dynamic` |
| 15 | Dependency Graph | L1 | [day-15-dependency-graph.md](./day-15-dependency-graph.md) | `terraform graph` |
| 16 | State Fundamentals | L2 | [day-16-state-fundamentals.md](./day-16-state-fundamentals.md) | `labs/00-local-basics` |
| 17 | Remote State | L2 | [day-17-remote-state.md](./day-17-remote-state.md) | `projects/00-state-bootstrap` |
| 18 | State Operations | L2 | [day-18-state-operations.md](./day-18-state-operations.md) | `practicals/05-rename-with-moved` |
| 19 | Environments | L2 | [day-19-environments.md](./day-19-environments.md) | separate roots vs workspaces |
| 20 | Modules Fundamentals | L2 | [day-20-modules-fundamentals.md](./day-20-modules-fundamentals.md) | `modules/naming`, `modules/tags` |
| 21 | Module Design | L2 | [day-21-module-design.md](./day-21-module-design.md) | `practicals/04-mini-module` |
| 22 | Module Versioning | L2 | [day-22-module-versioning.md](./day-22-module-versioning.md) | registry / git tags |
| 23 | Moved Blocks | L2 | [day-23-moved-blocks.md](./day-23-moved-blocks.md) | `practicals/05-rename-with-moved` |
| 24 | Import | L2 | [day-24-import.md](./day-24-import.md) | `import` block |
| 25 | VPC Architecture | L3 | [day-25-vpc-architecture.md](./day-25-vpc-architecture.md) | `projects/02-ecs-platform` (network.tf) |
| 26 | NAT and VPC Endpoints | L3 | [day-26-nat-and-endpoints.md](./day-26-nat-and-endpoints.md) | `projects/02-ecs-platform` |
| 27 | Security Groups and NACLs | L3 | [day-27-security-groups-and-nacls.md](./day-27-security-groups-and-nacls.md) | `labs/01-s3-static-data` |
| 28 | IAM | L3 | [day-28-iam.md](./day-28-iam.md) | `projects/03-eks-platform` (iam.tf) |
| 29 | EC2 | L3 | [day-29-ec2.md](./day-29-ec2.md) | EC2 + user_data |
| 30 | Application Load Balancer | L3 | [day-30-alb.md](./day-30-alb.md) | `projects/02-ecs-platform` |
| 31 | Auto Scaling | L3 | [day-31-auto-scaling.md](./day-31-auto-scaling.md) | ASG + scaling policy |
| 32 | Production S3 | L3 | [day-32-s3-production.md](./day-32-s3-production.md) | `labs/01-s3-static-data` |
| 33 | RDS | L3 | [day-33-rds.md](./day-33-rds.md) | `projects/02-ecs-platform` (database.tf) |
| 34 | Lambda | L3 | [day-34-lambda.md](./day-34-lambda.md) | Lambda + IAM + logs |
| 35 | Route 53 and ACM | L3 | [day-35-route53-and-acm.md](./day-35-route53-and-acm.md) | DNS + TLS |
| 36 | ECR | L3 | [day-36-ecr.md](./day-36-ecr.md) | `projects/03-eks-platform` |
| 37 | ECS/Fargate | L3 | [day-37-ecs-fargate.md](./day-37-ecs-fargate.md) | `projects/02-ecs-platform` |
| 38 | ECS Operations | L3 | [day-38-ecs-operations.md](./day-38-ecs-operations.md) | `projects/02-ecs-platform` |
| 39 | EKS Foundations | L3 | [day-39-eks-foundations.md](./day-39-eks-foundations.md) | `projects/03-eks-platform` |
| 40 | EKS Production | L3 | [day-40-eks-production.md](./day-40-eks-production.md) | `projects/03-eks-platform` |
| 41 | CI/CD | L4 | [day-41-ci-cd.md](./day-41-ci-cd.md) | `.github/workflows/terraform-checks.yml` |
| 42 | Terraform Testing | L4 | [day-42-terraform-testing.md](./day-42-terraform-testing.md) | `labs/00-local-basics/main.tftest.hcl` |
| 43 | Linting & Security Scanning | L4 | [day-43-linting-and-security.md](./day-43-linting-and-security.md) | tflint / checkov |
| 44 | Policy as Code | L4 | [day-44-policy-as-code.md](./day-44-policy-as-code.md) | OPA / Checkov policies |
| 45 | Cost Engineering | L4 | [day-45-cost-engineering.md](./day-45-cost-engineering.md) | Infracost / budgets |
| 46 | Observability & Secrets | L4 | [day-46-observability.md](./day-46-observability.md) | CloudWatch + Secrets Manager |
| 47 | Drift Detection & Recovery | L4 | [day-47-drift.md](./day-47-drift.md) | `plan -refresh-only` |
| 48 | Lifecycle & Disaster Recovery | L4 | [day-48-lifecycle.md](./day-48-lifecycle.md) | lifecycle meta-args + backups |
| 49 | Workspaces & State Boundaries | L4 | [day-49-workspaces-and-state-boundaries.md](./day-49-workspaces-and-state-boundaries.md) | workspaces vs roots |
| 50 | Provider & Terraform Upgrades | L4 | [day-50-terraform-upgrades.md](./day-50-terraform-upgrades.md) | lock file + HCP |
| 51 | Provider Aliases & Multi-Account | L4 | [day-51-provider-aliases.md](./day-51-provider-aliases.md) | `alias` providers |
| 52 | Multi-Account AWS & Multi-Region | L4 | [day-52-multi-account-aws.md](./day-52-multi-account-aws.md) | assume_role |
| 53 | Landing Zones & Governance | L4 | [day-53-landing-zones.md](./day-53-landing-zones.md) | account vending |
| 54 | Private Modules & Advanced Import | L4 | [day-54-private-modules.md](./day-54-private-modules.md) | registry / git source |
| 55 | Module Composition & DR | L4 | [day-55-module-composition.md](./day-55-module-composition.md) | composition patterns |
| 56 | Troubleshooting & Performance | L5 | [day-56-troubleshooting.md](./day-56-troubleshooting.md) | `TF_LOG`, `graph` |
| 57 | Production Code Review | L5 | [day-57-production-code-review.md](./day-57-production-code-review.md) | review checklist |
| 58 | Capstone 1 — Secure Web Platform | L5 | [day-58-capstone-1.md](./day-58-capstone-1.md) | `projects/01-static-site` |
| 59 | Capstone 2 — ECS/Fargate Platform | L5 | [day-59-capstone-2.md](./day-59-capstone-2.md) | `projects/02-ecs-platform` |
| 60 | Capstone 3 & Interview Bootcamp | L5 | [day-60-capstone-3-and-interview-bootcamp.md](./day-60-capstone-3-and-interview-bootcamp.md) | `projects/03-eks-platform`, interview banks |

## Merge log (duplicate files consolidated)

The following earlier duplicate files were merged into the canonical lesson above and removed so no day has two competing versions:

| Removed duplicate | Merged into | Reason |
|---|---|---|
| `day-42-testing.md` | Day 42 Terraform Testing | Same topic, one canonical lesson |
| `day-43-security-scanning.md` | Day 43 Linting & Security Scanning | Combined lint + scan |
| `day-46-secrets.md` | Day 46 Observability & Secrets | Operability pair |
| `day-47-drift-and-recovery.md` | Day 47 Drift Detection & Recovery | Same topic |
| `day-48-disaster-recovery.md` | Day 48 Lifecycle & Disaster Recovery | Lifecycle drives DR settings |
| `day-49-provider-upgrades.md` | Day 50 Provider & Terraform Upgrades | Upgrades grouped |
| `day-50-terraform-cloud-and-hcp.md` | Day 50 Provider & Terraform Upgrades | Remote ops folded in |
| `day-51-multi-account.md` | Day 51 Provider Aliases & Multi-Account | Identity boundaries |
| `day-52-multi-region.md` | Day 52 Multi-Account AWS & Multi-Region | Same theme |
| `day-53-multi-region.md` | Day 53 Landing Zones & Governance | Regions covered Day 52 |
| `day-54-advanced-data-and-imports.md` | Day 54 Private Modules & Advanced Import | Import depth |
| `day-55-disaster-recovery.md` | Day 55 Module Composition & DR | DR with composition |
| `day-56-performance-and-scale.md` | Day 56 Troubleshooting & Performance | Same theme |
| `day-57-troubleshooting.md` | Day 57 Production Code Review | Review + troubleshooting |
| `day-58-capstone-1-platform.md` | Day 58 Capstone 1 | Same capstone |
| `day-59-capstone-2-ecs.md` | Day 59 Capstone 2 | Same capstone |

## Rules

- Never commit secrets, `*.tfstate`, real `*.tfvars`, `.terraform/`, or plan files.
- Always review a `plan` before `apply`; never auto-apply to production.
- Use least-privilege IAM and remote state with locking/encryption for teams.
- Destroy disposable sandbox resources and verify cleanup to control cost.
- A passing CI check validates configuration only — it does not prove a deploy works.
