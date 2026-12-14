# Day 55 — Module Composition

| Field | Value |
|---|---|
| **Day** | 55 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 20–24, 33, 37. |
| **Cost** | Plan-only; use existing modules. |
| **Working dir** | `projects/02-ecs-platform` / `modules/` |

## 1. Learning objectives

By the end you can:
1. Compose small modules (vpc + alb + ecr + ecs) into a platform root.
2. Pass outputs between modules and avoid circular dependencies.
3. Decide module granularity and when composition beats one big module.
4. Keep composition testable, DRY, and environment-parameterized.

## 2. Concept

### Composition pattern

```
root (environments/prod)
├── module.vpc      → outputs: vpc_id, private_subnets, public_subnets
├── module.ecr      → output: repository_url
├── module.alb      → inputs: vpc, subnets, cert; outputs: target_group_arn
└── module.ecs      → inputs: cluster, task image(ecr), alb target group, subnets, roles
```

The root wires outputs → inputs. This is exactly how `projects/02-ecs-platform` is organized (`network.tf`, `ecs.tf`, `database.tf`, `modules/{vpc,alb,ecr,ecs}`).

### Passing data between modules

```hcl
module "vpc" {
  source      = "./modules/vpc"
  environment = var.environment
  cidr        = var.cidr
}

module "alb" {
  source            = "./modules/alb"
  vpc_id            = module.vpc.vpc_id
  public_subnets    = module.vpc.public_subnets
  certificate_arn   = aws_acm_certificate_validation.cert.certificate_arn
}

module "ecs" {
  source           = "./modules/ecs"
  cluster_name     = "${var.project}-${var.environment}"
  vpc_id           = module.vpc.vpc_id
  private_subnets  = module.vpc.private_subnets
  target_group_arn = module.alb.target_group_arn
  image            = "${module.ecr.repository_url}:${var.image_tag}"
}
```

### Granularity (misconception #1)

- **Too coarse**: one giant root with everything hard-coded → not reusable, huge blast radius.
- **Too fine**: 40 modules of one resource each → orchestration/interface overhead.
- **Sweet spot**: modules around a **cohesive concern** (network, compute platform, data, load balancing), composed by an environment root.
The repo's split (vpc/alb/ecr/ecs at the app level; tags/naming at the utility level) is a good balance.

### Circular dependencies (misconception #2)

Modules cannot reference each other in a cycle (A→B→A). Break cycles by:
- Inverting one dependency (pass an output down, not a peer reference).
- Using a data source or an intermediate value.
- Splitting state (Day 49) and passing via `remote_state`/parameters.

### Environment parameterization

The **same modules** are instantiated by different roots (`environments/dev`, `prod`) with different variables (sizes, counts, one-NAT vs multi-NAT). Don't fork modules per env.

## 3. Hands-on build

Read `projects/02-ecs-platform/*.tf` and map the data flow root→modules:

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** vpc (subnets/NAT/SGs) → alb (target group) → ecs (service) → database (RDS) with SG wiring. Validate passes; plan shows the composed stack.

## 4. Real-time task

**Task:** Add a dependency cleanly.
1. Add an output in `modules/vpc` (e.g., `database_subnets` or `vpc_cidr`).
2. Consume it in the root and pass to another module (e.g., RDS or a new SG).
3. `validate` + `plan`; confirm no cycles and correct wiring.

Acceptance: new output consumed without cycles; plan coherent.

## 5. Mini-project

Compose a new small platform from existing modules (sandbox/plan-only):
- vpc + ecr + alb + ecs + RDS.
- Parameterize `environment` so dev uses single NAT + small RDS.
- Document the interface (inputs/outputs) between modules.

Deliverable: root that reuses modules with environment-driven sizing.

## 6. Break-fix lab

**Fault:** `module.alb` references `module.ecs.target_group` while `module.ecs` references `module.alb.target_group_arn` → cycle.

**Symptom:** "Cycle: module.alb, module.ecs" during plan.

**Diagnosis:** trace references; find the back-edge.

**Root cause:** mutual dependency.

**Fix:** make the target group the ALB's output and pass it into ECS (one direction only); remove ECS→ALB back-reference by using the ALB-provided single target group.

## 7. Plan reasoning

Predict: adding a module adds its resources; changing a module output that feeds another module may cascade replacements. Composition means **understanding the graph** — predict which downstream resources change when an upstream output changes. Write the graph and verify with plan.

## 8. Production notes

- **Cohesive modules + thin environment roots.**
- **One-directional data flow**; avoid cycles.
- **Same modules across envs**, different variables.
- **Interface stability** (inputs/outputs) — version modules (Day 54).
- **Test composition** (Day 42 apply tests) on cheap stacks.

## 9. Interview practice (answer aloud)

1. **Q:** How do you compose Terraform modules?
   **A:** An environment root instantiates small cohesive modules and wires outputs→inputs; no cycles, one-directional.
2. **Q:** How to avoid circular dependencies?
   **A:** Invert the dependency (pass the output down), remove peer references, or split state and pass values.
3. **Q:** How coarse should modules be?
   **A:** Around a cohesive concern (network, compute platform, data); not one-resource modules nor one giant root.
4. **Q:** How do you support multiple envs without forking?
   **A:** Reuse the same modules with different variables/roots (sizes, NAT count, instance class).
5. **Q (scenario):** An upstream output change forces replacements downstream. How do you assess?
   **A:** Map the module graph, read the plan's `-/+` resources, confirm with a non-prod apply; use `moved`/careful rollout if addresses change.

## 10. Exit criteria & self-assessment

- [ ] Mapped the repo's module composition.
- [ ] Added an output and wired a new dependency.
- [ ] Composed a multi-module stack.
- [ ] Fixed a cycle.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 54](./day-54-private-modules.md) · Next: [Day 56 — Troubleshooting](./day-56-troubleshooting.md)
- Reference: [`../projects/02-ecs-platform/`](../projects/02-ecs-platform/)
