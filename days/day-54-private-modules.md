# Day 54 — Private Modules and Registry

| Field | Value |
|---|---|
| **Day** | 54 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 20–24; a Git provider (GitHub) and/or Terraform Cloud access. |
| **Cost** | Git hosting free tier; Terraform Cloud private registry free for small teams. |
| **Working dir** | `modules/` |

## 1. Learning objectives

By the end you can:
1. Publish and consume private modules from Git (tagged refs) and a private registry.
2. Version modules with semantic tags and pin consumers to refs.
3. Structure a module repo (README, examples, tests, CI).
4. Compare Git source, registry, and OCI-based module distribution.

## 2. Concept

### Module sources

```hcl
# Git with a pinned tag (recommended)
module "naming" {
  source = "git::https://github.com/org/terraform-modules.git//modules/naming?ref=v1.2.0"
}

# Private registry (Terraform Cloud/Enterprise)
module "naming" {
  source  = "app.terraform.io/org/naming/aws"
  version = "~> 1.2"
}
```

### Versioning rules (misconception #1)

- **Pin to a tag/ref** (`?ref=v1.2.0`), **not** a branch (`?ref=main`). A branch moves; tags are immutable references. Branch refs cause unreproducible builds and surprise changes.
- Use **semantic versioning**: breaking change = major bump; new optional input = minor; fix = patch.
- Registry `version` constraints (`~> 1.2`) let patch/minor updates in a controlled way.

### Module repo structure

```
terraform-modules/
├── modules/
│   ├── naming/
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   ├── versions.tf
│   │   ├── README.md
│   │   └── examples/basic/main.tf
│   └── tags/
└── .github/workflows/ci.yml   # fmt, validate, tflint, test on every PR
```

Each module: declared `required_providers`, inputs with validation, outputs, example, and tests (Day 42). This repo's `modules/tags` and `modules/naming` follow the pattern.

### Private registry vs Git (misconception #2)

- **Git source**: zero extra infra, works offline with credentials, but no version constraint solving/UI.
- **Registry**: version constraints, docs, change history, access control; great for org-wide reuse.
- **OCI**: newer distribution method for modules—usable when you already have an OCI registry.

Don't over-engineer: start with a Git monorepo of modules + tags; move to a registry when reuse/version-solving grows.

### Publishing (GitHub example)

```bash
# in terraform-modules repo
git tag v1.2.0
git push origin v1.2.0
```

Consumers pin `?ref=v1.2.0`. For a TFC private registry, connect the VCS repo; modules are discovered by repo naming/layout.

## 3. Hands-on build

Consume the existing modules by Git-style local path (simulating a private module):

```hcl
module "naming" {
  source  = "../modules/naming"
  project = "app"
  environment = "dev"
  region  = "us-east-1"
}
```

```bash
cd modules/naming
terraform init -backend=false
terraform validate
```

**Predict:** module validates; consuming it requires inputs declared with types/validation.

## 4. Real-time task

**Task:** Pin to a tag (simulated).
1. In a scratch repo, reference a module via `?ref=v1.0.0`.
2. Change the module and tag `v1.1.0`; update the `ref` and `terraform init`.
3. Confirm the consumer only changes when the `ref` changes (true pinning).

Acceptance: consumer is stable across module `main` changes until `ref` is bumped.

## 5. Mini-project

Package `modules/naming` for reuse:
- README with inputs/outputs table + usage.
- `examples/basic`.
- CI running fmt/validate/test.
- A tagged release `v1.0.0`.

Deliverable: publish-ready module + tag + CI green.

## 6. Break-fix lab

**Fault:** two consumers reference the same module from `?ref=main`; a module change breaks one consumer's plan.

**Symptom:** unexpected plan diffs/failures after the module's `main` changed.

**Diagnosis:** consumers track `main`; module change propagated instantly.

**Root cause:** unpinned branch reference.

**Fix:** pin to a release tag; introduce changes via new tags; add CI to test consumers on new module versions before bumping refs.

## 7. Plan reasoning

Predict: changing `?ref=v1.0.0` → `v1.1.0` re-inits the module; if the module changed resource shapes, you may see plan diffs/moves. Changing a local `source` path changes module resolution. Treat module upgrades like provider upgrades (test in non-prod, use `moved` blocks in modules).

## 8. Production notes

- **Pin refs/tags**; never `?ref=main` for shared/prod modules.
- **Semantic versioning**; document changes; changelog.
- **CI per module** (fmt/validate/lint/test) + example coverage.
- **Registry** when reuse scales; access-controlled.
- **Cost**: hosting free-to-cheap; the risk is unpinned change → outages.

## 9. Interview practice (answer aloud)

1. **Q:** How do you version and consume private modules?
   **A:** Publish to Git/registry, tag releases (semver), consume with `?ref=vX.Y.Z` or `version = "~> X.Y"`.
2. **Q:** Why not `?ref=main`?
   **A:** It moves; consumers change unpredictably and builds aren't reproducible. Pin tags.
3. **Q:** Git vs private registry?
   **A:** Git: simple, no extra infra, no version solving; registry: version constraints/docs/access control for org-wide reuse.
4. **Q:** What belongs in a module repo?
   **A:** main/variables/outputs/versions, README with I/O and usage, example(s), tests, and CI.
5. **Q (scenario):** A shared module change broke prod. Prevention?
   **A:** Pin to tags, test module changes in non-prod, CI to validate consumers, and release via semver with changelogs.

## 10. Exit criteria & self-assessment

- [ ] Consumed a module via path/Git source.
- [ ] Pinned to a tag and demonstrated stability.
- [ ] Packaged a module (docs/example/CI).
- [ ] Explained refs vs branches.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 53](./day-53-landing-zones.md) · Next: [Day 55 — Module Composition](./day-55-module-composition.md)
- Reference: [`../modules/`](../modules/)
