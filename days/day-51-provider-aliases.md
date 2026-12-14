# Day 51 — Provider Aliases and Multi-Region

| Field | Value |
|---|---|
| **Day** | 51 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 16, 19. |
| **Cost** | Multi-region resources bill in both regions; use small resources, destroy promptly. |
| **Working dir** | `modules/` / new `labs/05-multi-region` |

## 1. Learning objectives

By the end you can:
1. Configure multiple `aws` provider configurations with aliases (multi-region, multi-account/role).
2. Pass aliased providers into modules via `providers = { ... }`.
3. Explain why `us-east-1` is special for CloudFront ACM and global services.
4. Avoid the "provider inheritance" trap in modules.

## 2. Concept

### Aliased providers

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "west"
  region = "us-west-2"
}

resource "aws_s3_bucket" "east" {
  bucket = "app-east"
}

resource "aws_s3_bucket" "west" {
  provider = aws.west
  bucket   = "app-west"
}
```

`provider = aws.west` selects the aliased config for a resource/module.

### Passing providers to modules

```hcl
module "replica" {
  source = "./modules/regional-bucket"

  providers = {
    aws = aws.west
  }

  name = "app-replica"
}
```

Modules **do not inherit** aliased providers implicitly if you set `providers` — you must map them. If you don't pass any, the module gets the default provider. This is the common trap:

- **Wrong:** assume a child module using `aws.west` alias works without passing it.
- **Right:** module should declare which provider config it needs; parent maps `aws = aws.west`.

### Multi-region patterns

| Pattern | Use |
|---|---|
| Same account, two regions (aliases) | S3 replication, cross-region DR, global+regional (CloudFront+ACM us-east-1) |
| Multi-account (`assume_role` provider) | prod/dev isolation (Day 52) |
| `aws.global` in us-east-1 | IAM/CloudFront/ACM-for-CloudFront, Route 53 |

```hcl
provider "aws" {
  alias  = "global"
  region = "us-east-1"
}
```

### Common misconceptions

- **"Provider region can be changed per resource with `region =`."** Not on `aws` provider resources generally; use **aliases**.
- **"Modules inherit aliases automatically."** Only the default provider is implicit; aliases must be passed via `providers`.
- **"CloudFront ACM goes in the app region."** Must be **us-east-1** (alias/global provider).

## 3. Hands-on build

Create a two-region S3 setup in `labs/05-multi-region`:
- Default provider east; alias `west`.
- Two buckets (one per region).
- Optional: replication role + `aws_s3_bucket_replication_configuration`.

```bash
cd labs/05-multi-region
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** two buckets (east + west), replication `+` if included. Cost trivial at rest.

## 4. Real-time task

**Task:** Prove alias routing.
1. Apply two buckets via default + `aws.west`.
2. `aws s3api get-bucket-location --bucket app-east` → `us-east-1`; west → `us-west-2`.
3. Delete a region bucket and confirm the other is untouched (scoped blast radius).

Acceptance: buckets created in the correct regions; regional actions target the right provider.

## 5. Mini-project

Global + regional split:
- `aws.global` (us-east-1) for an ACM cert referenced by CloudFront.
- Default regional provider for the app.
- Module receiving `providers = { aws = aws.global }` for the cert.

Deliverable: working config proving the alias is required for CloudFront.

## 6. Break-fix lab

**Fault:** a module expected to deploy in `us-west-2` creates resources in `us-east-1` instead.

**Symptom:** resources land in the default region.

**Diagnosis:** module didn't receive `providers`; it used the default provider.

**Root cause:** aliased provider not passed to the child module.

**Fix:** add `providers = { aws = aws.west }` at the module call (or set the module's expectation explicitly); re-plan.

## 7. Plan reasoning

Predict: two resources with different `provider` → two independent resources (one per region). Passing a different alias to a module changes the **region** of all its resources (often replacement `-/+` because region is immutable). Write and verify—treat alias changes as regional moves (migrate carefully).

## 8. Production notes

- **Aliases** for multi-region/global; pass `providers` to modules.
- **`us-east-1` global** for CloudFront ACM/IAM.
- **Alias changes = region changes** → plan for replacement/migration.
- **Multi-account** via `assume_role` providers (Day 52).
- **Cost**: multi-region duplicates resources; scope and destroy labs.

## 9. Interview practice (answer aloud)

1. **Q:** How do you deploy to two regions in one root?
   **A:** Two `aws` provider blocks, one aliased; set `provider = aws.<alias>` per resource/module.
2. **Q:** How do modules receive an aliased provider?
   **A:** Parent passes `providers = { aws = aws.west }`; aliases aren't implicit.
3. **Q:** Why us-east-1 alias for CloudFront?
   **A:** CloudFront/global services require ACM/IAM in us-east-1.
4. **Q:** What happens if you change a module's provider alias/region?
   **A:** Its resources are created in the new region → typically replacement/migration.
5. **Q (scenario):** Resources created in the wrong region despite an alias being defined — cause?
   **A:** The alias wasn't applied to the resource/module (`provider`/`providers` missing), so the default provider was used.

## 10. Exit criteria & self-assessment

- [ ] Configured aliased providers.
- [ ] Passed providers into a module.
- [ ] Proved regional routing.
- [ ] Explained us-east-1 global requirement.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 50](./day-50-terraform-upgrades.md) · Next: [Day 52 — Multi-Account AWS](./day-52-multi-account-aws.md)
