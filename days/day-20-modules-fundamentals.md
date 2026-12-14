# Day 20 — Modules Fundamentals

| Field | Value |
|---|---|
| **Day** | 20 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–19. |
| **Cost** | None. |
| **Working dir** | `modules/naming`, `modules/tags`, `practicals/04-mini-module` |

## 1. Learning objectives

By the end you can:
1. Explain what a module is and the root vs child module distinction.
2. Call a local module with `source`, inputs (`variables`), and outputs.
3. Read and reuse the repo's `modules/naming` and `modules/tags`.
4. Explain module encapsulation and why outputs are the only interface back to the caller.

## 2. Concept

### What a module is

A module is just **a directory of `.tf` files**. Any directory is a module. The directory you run `terraform` in is the **root module**; any module it calls is a **child module**.

```
root/                # root module (you run terraform here)
  main.tf            # module "tags" { source = "../modules/tags" ... }
modules/tags/        # child module
  main.tf            # variables (inputs), locals, resources, outputs
  variables.tf
  outputs.tf
  versions.tf
```

### Calling a module

```hcl
module "tags" {
  source = "../modules/tags"

  project     = var.project
  environment = var.environment
  owner       = "platform-team"
  extra       = { CostCenter = "1234" }
}

# use its output
resource "terraform_data" "app" {
  input = { tags = module.tags.tags }
}
```

- `source` = where the module lives (local path, registry, git).
- The block **label** (`tags`) is the module instance name → address `module.tags`.
- Inputs = the module's `variable`s; outputs = the module's `output`s.

### Module encapsulation (misconception #1)

The caller **cannot reference resources inside a module** directly (e.g., `module.tags.aws_xxx.y` is invalid). Only declared **outputs** are visible. This is intentional encapsulation: the module owns its internals; its outputs are the contract.

### The repo's modules

`modules/tags`:

```hcl
locals {
  tags = merge(
    { Project = var.project, Environment = var.environment, ManagedBy = "Terraform", Owner = var.owner },
    var.extra
  )
}
```

`modules/naming`:

```hcl
locals {
  prefix = "${var.project}-${var.environment}"
}
```

Both are small, single-purpose, version-pinned, with validated inputs — the model to follow.

### Module address and state

When you call a module, its resources appear in state under `module.<label>.<resource>`:

```
module.tags.terraform_data.example   # (if it had resources)
```

This matters for `state mv` (Day 18) and refactors (Day 23): moving a resource *into* a module is an address change.

### Common misconceptions

- **"Modules are packages you install."** They're directories; `source` can be local, registry, or git.
- **"You can access any internal resource output."** Only declared outputs are accessible.
- **"A module must have a provider block."** Child modules should **not** declare providers/backends; the root controls them.

## 3. Hands-on build

```bash
cd practicals/04-mini-module
terraform init -backend=false
terraform validate
terraform plan
```

Read `main.tf` and `modules/greeter/main.tf`. Identify: the module `source`, its input variables, its output, and how the root consumes it.

Then call the repo modules from a scratch root `practicals/20-modules/`:

```hcl
module "naming" {
  source      = "../../modules/naming"
  project     = "shop"
  environment = "dev"
}

module "tags" {
  source      = "../../modules/tags"
  project     = "shop"
  environment = "dev"
  owner       = "platform-team"
  extra       = { CostCenter = "1234" }
}

output "prefix" { value = module.naming.prefix }
output "tags"   { value = module.tags.tags }
```

**Predict:** two modules initialized, no cloud resources; outputs `shop-dev` and the merged tag map, with `extra` overriding defaults if keys collide.

## 4. Real-time task

**Task:** Prove encapsulation.
1. Try to reference an internal resource: `output "bad" { value = module.tags.<internal> }`.
2. Observe the error (no such attribute).
3. Add a proper output to the module and reference that instead.

Acceptance: you can explain that only declared outputs cross the module boundary, and you added one cleanly.

## 5. Mini-project

`practicals/21-module-composition/`:
- Create `modules/app/` with inputs `name`, `environment`, `tags` and outputs `id`.
- Root calls it twice via `for_each = toset(["dev","prod"])`, passing `tags = module.tags.tags` and `name = module.naming.prefix`.
- Outputs per instance: `{ for k, m in module.app : k => m.id }`.

Verify with `terraform output -json`. Document the module contract (inputs/outputs) in the module README.

## 6. Break/fix lab

**Fault:** put a `backend` block inside a child module (`modules/app/versions.tf`).

**Symptom:** `Error: Invalid backend configuration` / "Backend configuration is not allowed in child modules."

**Diagnosis:** the error names the offending file/block.

**Root cause:** only the root module configures the backend.

**Fix:** remove the backend block from the child; keep `required_version`/`required_providers` there, backend only in the root.

## 7. Plan reasoning

Predict: calling a module with a `for_each` of 2 keys creates `module.app["dev"]` and `module.app["prod"]` — two instances. Removing a key destroys only that instance. Changing a module *input* that feeds a resource argument yields `~` (or `-/+` if immutable). Write predictions, then verify with `plan` and `state list`.

## 8. Production notes

- **Small, single-purpose modules** (naming, tags, one service) compose better than monoliths.
- **Pin module versions** (Day 22) — local paths are fine for learning; use versioned registry/git for production.
- **Document the contract** (variables + outputs + example) so callers don't guess.
- **No providers/backends in child modules** — let the root own them; pass provider aliases if needed (`providers = { aws = aws.west }`).

## 9. Interview practice (answer aloud)

1. **Q:** What is a module?
   **A:** A directory of `.tf` files. The root is where you run Terraform; child modules are called via `module` blocks.
2. **Q:** How does a caller access values from a module?
   **A:** Only through the module's declared outputs; internal resources are encapsulated.
3. **Q:** Can a child module define a backend or provider?
   **A:** It shouldn't; the root configures backends and providers. Child modules may declare `required_providers` constraints.
4. **Q:** How do module instances appear in state?
   **A:** As `module.<label>.<resource>` (or `module.<label>["key"]` with `for_each`).
5. **Q (scenario):** You refactor a flat config into a module; plan shows destroy/create. Fix?
   **A:** Add `moved` blocks mapping `resource.x` → `module.<label>.resource.x` so Terraform re-addresses instead of recreating.

## 10. Exit criteria & self-assessment

- [ ] Called local and repo modules with inputs/outputs.
- [ ] Explained encapsulation (outputs only).
- [ ] Composed two modules in a root.
- [ ] Removed an illegal backend from a child module.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 19](./day-19-environments.md) · Next: [Day 21 — Module Design](./day-21-module-design.md)
- Modules: [`../modules/naming/`](../modules/naming/), [`../modules/tags/`](../modules/tags/)
