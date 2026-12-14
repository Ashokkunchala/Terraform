# Day 22 — Module Versioning

| Field | Value |
|---|---|
| **Day** | 22 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Days 20–21. |
| **Cost** | None. |
| **Working dir** | `modules/`, repo design |

## 1. Learning objectives

By the end you can:
1. Source modules from local paths, the registry, and git, and pin versions appropriately.
2. Apply semantic versioning to modules and explain breaking vs non-breaking changes.
3. Explain why unpinned module sources are a supply-chain and reproducibility risk.
4. Upgrade a module version deliberately with a reviewed plan.

## 2. Concept

### Module sources

```hcl
# local (learning / monorepo)
module "tags" { source = "../modules/tags" }

# public registry (versioned)
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"
}

# private registry (Terraform Cloud/Enterprise)
module "app" {
  source  = "app.terraform.io/myorg/app/aws"
  version = "1.4.2"
}

# git (pin to a tag or commit — NEVER a moving branch)
module "app" {
  source = "git::https://github.com/myorg/terraform-aws-app.git?ref=v1.4.2"
}
```

| Source | Pin with | Reproducible |
|---|---|---|
| local path | (monorepo commit) | yes (same repo) |
| registry | `version = "~> x.y"` | yes (lock via registry) |
| git | `?ref=<tag|commit>` | yes |
| git `?ref=main` | — | **no** (moves) |

### Semantic versioning for modules

`MAJOR.MINOR.PATCH`:
- **MAJOR** — breaking change (removed/renamed required input, removed output, changed default that alters resources).
- **MINOR** — backward-compatible feature (new optional input/output).
- **PATCH** — bug fix, docs, no interface change.

Consumers pin a range (`~> 1.4`) or exact (`1.4.2`). The `~>` operator allows safe patch/minor updates within a major.

### Why pinning matters (misconception #1)

`source = "git::...?ref=main"` or an unpinned registry module means **CI today ≠ CI tomorrow**. An upstream change can alter your plan without any change in your repo. Pin to tags/commits and upgrade deliberately.

### Module version ≠ provider version

You pin **both** independently:
- provider versions in `required_providers`,
- module versions in the `version` argument.
Upgrading a module may require a new provider major; read the module changelog.

### Upgrading deliberately

```bash
terraform init -upgrade     # updates modules/providers within constraints
terraform plan              # review what changed
# if breaking, update config, test, then merge
```

Treat module upgrades like dependency upgrades: branch, bump, plan in non-prod, review, merge.

### Common misconceptions

- **"Local modules don't need versioning."** In a monorepo they share the repo commit; across repos you must pin.
- **"A patch bump is always safe."** Usually, but a module bug fix can still change a plan; always review.
- **"`init -upgrade` is safe in CI."** No — it resolves new versions; CI should use the locked/pinned versions.

## 3. Hands-on build

Inspect the repo's module usage: `projects/03-eks-platform/main.tf` pins registry modules:

```hcl
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"
}
```

**Predict:** `~> 6.0` allows `6.x` (safe minor/patch), not `7.0`. `~> 21.0` allows `21.x`. These protect against major breaking changes while allowing fixes.

Demonstrate in a scratch root that different constraints resolve differently:

```bash
cd practicals/22-module-versioning
terraform init -backend=false
terraform validate
terraform providers      # or check the lock file
```

## 4. Real-time task

**Task:** Pin a local module via git tag (simulate a repo).
1. In a temp repo (outside the workspace or a scratch dir), commit `modules/tags` and tag `v1.0.0`, then `v1.1.0` (add an optional input).
2. Reference it with `?ref=v1.0.0` and `terraform init`.
3. Bump to `?ref=v1.1.0`, `init -upgrade`, and `plan` — confirm backward-compatible change.
4. Reference `?ref=main` and note the reproducibility risk.

Acceptance: you can state why `?ref=v1.1.0` is reproducible and `?ref=main` is not.

## 5. Mini-project

Add a `VERSION` + `CHANGELOG.md` to `modules/tags` and `modules/naming`:
- Define the contract (inputs/outputs).
- Document a `1.1.0` feature (e.g., new `extra` handling) and a hypothetical `2.0.0` breaking change (rename an output).
- Write consumer examples pinning `~> 1.0`.

Deliverable: semver-correct changelog + pinned consumer example.

## 6. Break/fix lab

**Fault:** reference a git module with a nonexistent ref: `?ref=v9.9.9`.

**Symptom:** `Failed to download module ... reference not found` / `couldn't find remote ref`.

**Diagnosis:** `terraform init` names the ref; check available tags (`git tag`).

**Root cause:** tag/branch doesn't exist.

**Fix:** use an existing tag/commit; re-init.

## 7. Plan reasoning

Predict: bumping a module from `v1.0.0`→`v1.1.0` that only adds an optional input → **no resource changes**. Bumping to a major that changes a default (e.g., enables versioning) → `plan` shows the resulting changes. Write both, then verify.

## 8. Production notes

- **Always pin** module sources (registry `~>`, git tag/commit). Never `main`.
- **Vet third-party modules** — read the code or at least the security posture; modules can create IAM/network resources.
- **Read changelogs** before minor/major bumps; run `plan` in non-prod.
- **Private registry** for org modules gives governance + versioning + access control (Day 54).
- Supply chain: pinned modules + committed lock files = reproducible builds.

## 9. Interview practice (answer aloud)

1. **Q:** How do you pin a git module?
   **A:** `?ref=<tag-or-commit>`, never a branch like `main`.
2. **Q:** What does `~> 1.4` allow?
   **A:** `>= 1.4, < 2.0` — minor/patch within major 1.
3. **Q:** Why is an unpinned module dangerous?
   **A:** It's non-reproducible; upstream changes can alter your plan without a change in your repo (supply-chain risk).
4. **Q:** How do you upgrade a module safely?
   **A:** Branch, bump the constraint/ref, `init -upgrade`, review plan in non-prod, read changelog, then merge.
5. **Q (scenario):** A plan changes overnight with no repo edits. Likely cause?
   **A:** A moving module ref (`main`) or an `init -upgrade` in CI resolved a newer version. Pin refs and commit lock files; avoid `-upgrade` in CI.

## 10. Exit criteria & self-assessment

- [ ] Sourced modules from local/registry/git with pins.
- [ ] Explained semver for modules.
- [ ] Demonstrated reproducible vs moving refs.
- [ ] Upgraded a module deliberately.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 21](./day-21-module-design.md) · Next: [Day 23 — Moved Blocks](./day-23-moved-blocks.md)
- Example pin: [`../projects/03-eks-platform/main.tf`](../projects/03-eks-platform/main.tf)
