# Day 04 — Providers

| Field | Value |
|---|---|
| **Day** | 04 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–03. |
| **Cost** | None (we configure, we don't apply cloud resources). |
| **Working dir** | `labs/01-s3-static-data` |

## 1. Learning objectives

By the end you can:
1. Declare providers with `required_providers` and pin `source` + `version`.
2. Explain the lock file (`.terraform.lock.hcl`) and when it changes.
3. Configure a provider (`region`, `default_tags`) and use provider aliases.
4. Upgrade a provider deliberately with `init -upgrade` and explain the risk.

## 2. Concept

### What a provider is

A provider is a plugin that implements resources/data sources for an API (AWS, Azure, GCP, Kubernetes, random, etc.). `terraform init` downloads it into `.terraform/providers/` and records exact versions in `.terraform.lock.hcl`.

### Declaring providers (modern syntax)

```hcl
terraform {
  required_version = ">= 1.9.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"     # registry address
      version = ">= 6.0, < 7.0"     # constraint, not an exact pin
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}
```

- `source` = `namespace/type` on the registry.
- `version` = a **constraint**; Terraform picks the newest version that satisfies it and **locks** it.
- The lock file pins the *exact* resolved version + checksums so every machine/CI gets identical provider binaries.

### Provider configuration

```hcl
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "Terraform"
    }
  }
}
```

- `default_tags` merges tags into every taggable resource the provider creates — reduces duplication and enforces standards.
- Credentials should come from the environment/role, **never** hardcoded in the provider block.

### Aliases (multiple configs of one provider)

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "west"
  region = "us-west-2"
}

resource "aws_s3_bucket" "replica" {
  provider = aws.west        # use the aliased provider
  bucket   = "myapp-replica"
}
```

Aliases are the foundation of multi-region and multi-account work (Days 51–52).

### Version constraints (memorize the operators)

| Constraint | Meaning |
|---|---|
| `= 6.0.0` | exact |
| `!= 6.0.1` | not this version |
| `> 6.0, < 7.0` | range |
| `>= 6.0` | minimum |
| `~> 6.0` | `>= 6.0, < 7.0` (pessimistic: allows patch/minor per position) |
| `~> 6.0.0` | `>= 6.0.0, < 6.1.0` |

`~>` is the common "allow safe upgrades" operator. The repo uses `>= 6.0, < 7.0` for AWS v6.

### Lock file behaviour (misconception #1)

`.terraform.lock.hcl` is **not** auto-updated by `plan`/`apply`. It changes only when:
- you run `terraform init` and the constraint requires a different version, or
- you run `terraform init -upgrade` (deliberate).
**Commit the lock file**; otherwise CI may resolve different providers than your laptop.

### Common misconceptions

- **"`version` in `required_providers` pins the version."** It constrains; the lock file pins.
- **"Aliases are a second provider."** They are additional configurations of the same provider type.
- **"Credentials belong in the provider block."** Use env vars / instance role / OIDC; hardcoding leaks secrets.

## 3. Hands-on build

Open `labs/01-s3-static-data/versions.tf`:

```hcl
terraform {
  required_version = ">= 1.9.0, < 2.0.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, < 7.0"
    }
  }
}
```

Inspect `labs/01-s3-static-data/providers.tf`, then run (no apply):

```bash
cd labs/01-s3-static-data
terraform init -backend=false          # downloads AWS provider, writes lock file
terraform providers                    # shows required + installed versions
terraform version                      # shows Terraform + provider versions
```

Open `.terraform.lock.hcl` and note the resolved AWS version and the `h1:` checksums. **Predict:** with `>= 6.0, < 7.0`, init picks the newest 6.x available at download time and locks it.

## 4. Real-time task

**Task:** Add a second provider and a duplicate-region alias.
1. In a scratch folder `practicals/07-providers/`, declare `aws` (default `us-east-1`) and `random`.
2. Add `random_id` (8 bytes) and output its `hex`.
3. Add an `aws` alias `west` (`us-west-2`) and configure a `null_resource`/`terraform_data` that references the alias conceptually (document that the resource is illustrative).
4. Run `init` (real registry download) and `providers` to show both providers.

Acceptance: `terraform providers` lists `hashicorp/aws` and `hashicorp/random` with versions; `.terraform.lock.hcl` includes both.

## 5. Mini-project

Take `labs/01-s3-static-data` and add a `random` provider to suffix a bucket name:
- `random_id.bucket_suffix` (byte_length = 4),
- reference it in `bucket = "myapp-${random_id.bucket_suffix.hex}"` (do **not** apply — plan only).
Explain in a comment why `random_id` creates a stable, non-recreating suffix (stored in state) versus `timestamp()` (changes every plan).

Requirements: `fmt -check` clean, `validate` passes, `plan` (no apply) shows the random id and bucket. **Do not apply** — this creates a real bucket.

## 6. Break/fix lab

**Fault:** change the AWS constraint to `version = "~> 3.0"` and run `terraform init`.

**Symptom:** `Failed to query available provider packages` / `no available releases match the constraints`.

**Diagnosis:** read the constraint; AWS provider is at major 6, so `~> 3.0` is unsatisfiable.

**Root cause:** constraint targets an old major that no longer satisfies required Terraform/other constraints or is too low.

**Fix:** restore `>= 6.0, < 7.0` (or `~> 6.0`), delete nothing else, re-run `init`, then `terraform providers` to confirm.

## 7. Plan reasoning

After adding `random_id`, predict: a `random_id` create (`+`), a new bucket create (`+`), plus outputs. No destroys. The bucket name is **unknown at plan time** (contains `random_id.hex`), so the plan shows `(known after apply)` for the bucket name. Write that down, then confirm in `plan`.

## 8. Production notes

- **Commit `.terraform.lock.hcl`.** Never commit `.terraform/`.
- **Upgrade deliberately:** `terraform init -upgrade` in a branch, review the new lock diff, then plan in a non-prod workspace before merging.
- **Credentials via OIDC/roles**, not provider blocks. Least privilege per provider identity (Days 28, 41).
- **Provider version is a supply-chain surface** — pin and review changelogs for breaking changes.
- AWS provider `>= 6.0` is a major bump from v5; re-validate every project when the major changes.

## 9. Interview practice (answer aloud)

1. **Q:** What does `terraform init` actually do for providers?
   **A:** Resolves versions against constraints, downloads plugins to `.terraform/`, writes/updates `.terraform.lock.hcl` with checksums.
2. **Q:** Why commit the lock file?
   **A:** It pins exact provider versions + hashes so every machine and CI run uses identical providers, making plans reproducible.
3. **Q:** Difference between version constraint and lock file?
   **A:** Constraint is a range; the lock file records the single resolved version and provides integrity/supply-chain protection.
4. **Q:** What are provider aliases used for?
   **A:** Multiple configurations of one provider type — e.g., different regions/accounts — selected per resource with `provider = aws.alias`.
5. **Q (scenario):** CI plan differs from local plan after a provider release. Why, and fix?
   **A:** CI didn't have a committed/consistent lock file (or ran `-upgrade`). Commit `.terraform.lock.hcl` and avoid `-upgrade` in CI; use identical Terraform versions.

## 10. Exit criteria & self-assessment

- [ ] Wrote `required_providers` with source + constraints.
- [ ] Inspected the lock file and explained its role.
- [ ] Configured `default_tags` and an alias.
- [ ] Demonstrated a failed constraint and fixed it.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 03](./day-03-hcl-syntax.md) · Next: [Day 05 — Resources](./day-05-resources.md)
- Lab: [`../labs/01-s3-static-data/`](../labs/01-s3-static-data/)
