# Day 13 — Data Sources

| Field | Value |
|---|---|
| **Day** | 13 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–12; AWS credentials optional (read-only calls). |
| **Cost** | None if you only read; plan may call AWS read APIs (free-tier read operations). |
| **Working dir** | `labs/01-s3-static-data` |

## 1. Learning objectives

By the end you can:
1. Declare a data source and read its attributes.
2. Distinguish data sources from resources and explain plan behavior (`<=` read).
3. Use data sources for account/region/AZ discovery and for referencing existing infrastructure.
4. Avoid the "data source depends on something created this run" pitfall and know when `depends_on` is acceptable.

## 2. Concept

### Data source anatomy

```hcl
data "aws_caller_identity" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}

output "account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "azs" {
  value = data.aws_availability_zones.available.names
}
```

- `data "TYPE" "NAME" { ... }` reads an existing object.
- Address = `data.TYPE.NAME`.
- Plan symbol `<=` = read during plan/apply.
- Data sources never create/destroy cloud objects.

### Data vs resource (recap)

| | resource | data |
|---|---|---|
| Lifecycle | managed | read-only |
| Plan | `+ ~ -` | `<=` |
| Delete | deletes | nothing |
| Use | create infra | discover/compose existing |

### Common uses

- Discover the current account/region (`aws_caller_identity`, `aws_region`).
- List AZs to spread subnets (`aws_availability_zones`).
- Read an existing VPC/subnet/AMI/secret by filters.
- Read a remote state output (`terraform_remote_state`, Day 55).

```hcl
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}
```

### The dangerous pattern: data source needing a just-created resource

```hcl
# ANTI-PATTERN
data "aws_iam_policy_document" "x" {}
data "aws_iam_policy" "y" {
  arn = aws_iam_policy.this.arn   # data depends on a resource => apply-time unknown
}
```

Some data sources must be read at apply because their arguments are unknown at plan. This can produce "data source read during apply" and unexpected ordering. Prefer referencing the resource attribute directly, or use `depends_on` when the data source has no argument linking it.

### Common misconceptions

- **"Data sources are free because they're read-only."** They still make API calls (rate-limited, occasionally billed); a plan may fail if credentials are wrong even with no resources to create.
- **"Data source values are always known at plan."** If arguments are unknown until apply, the read is deferred to apply.
- **"`depends_on` never applies to data."** It can, to force ordering for provider-populated values (use sparingly).

## 3. Hands-on build

```bash
cd labs/01-s3-static-data
terraform init -backend=false
terraform validate
terraform plan
```

This lab uses AWS since it reads provider data (it may also create S3 resources — **review before apply**). Inspect `main.tf` for `data` blocks and note the `<=` reads in the plan. If you do not want to touch AWS, mirror the pattern in the cloud-free lab with a `terraform_data` "lookup" (illustrative).

Add account discovery (read-only):

```hcl
data "aws_caller_identity" "current" {}
output "account" {
  value = data.aws_caller_identity.current.account_id
}
```

**Predict:** the plan shows `<= data.aws_caller_identity.current` read and one output; no resource created by the data source.

## 4. Real-time task

**Task:** Discover AZs and build a stable subnet map.
1. `data "aws_availability_zones" "az" { state = "available" }`.
2. `locals.az_subnets = { for i, az in data.aws_availability_zones.az.names : az => cidrsubnet("10.0.0.0/16", 8, i) }` (take first 3 with `slice`).
3. Output the map.

Acceptance: keys are AZ names; adding a new AZ later doesn't renumber existing subnets (keys stay AZ-based). This is the exact pattern AWS production modules use.

## 5. Mini-project

`labs/04-data-sources/` (create it as a runbook + minimal `.tf`):
- Read `aws_region`, `aws_caller_identity`, `aws_availability_zones`.
- Read one existing S3 bucket by name via `data "aws_s3_bucket"` (or a bucket you own) — **do not create**.
- Output a `context` object `{ account, region, az_count }`.

Run `init -backend=false`, `validate`, and `plan` (read-only). If you lack AWS access, document the expected output and skip the API call.

## 6. Break/fix lab

**Fault:** filter a data source that matches nothing, e.g. `aws_ami` with `name = ["does-not-exist-*"]`.

**Symptom:** `Your query returned no results. Please change your search criteria and try again.`

**Diagnosis:** broaden filters; check `owners`/`most_recent`; use `terraform console` to test filters where supported.

**Root cause:** no object matches the filter.

**Fix:** correct the filter values (and `owners`); re-plan.

## 7. Plan reasoning

For a pure discovery data source (known filters), predict `<=` read at plan and a known value afterwards. For a data source whose argument comes from a resource being created, predict the read is deferred to apply and any outputs are `(known after apply)`. Write both predictions.

## 8. Production notes

- Data sources make **API calls** — a plan can fail on permissions even with nothing to create; grant least-privilege read.
- Avoid chaining a data source off a resource created in the same apply; reference the resource attribute instead.
- Cache expensive lookups in `locals` within a run.
- For existing infrastructure you intend to manage, use **import** (Day 24), not just a data source — data sources don't own lifecycle.

## 9. Interview practice (answer aloud)

1. **Q:** Resource vs data source in one sentence?
   **A:** A resource manages lifecycle; a data source only reads existing objects and never changes them.
2. **Q:** Why might a plan fail when you only have data sources?
   **A:** Data sources still call provider APIs; bad credentials/permissions or empty filters fail the read.
3. **Q:** When does a data source read happen at apply instead of plan?
   **A:** When its arguments are unknown until apply (e.g., derived from a resource being created).
4. **Q:** How do you avoid the data-source-created-this-run problem?
   **A:** Reference the resource attribute directly instead of re-reading it, or add a minimal, justified `depends_on`.
5. **Q (scenario):** You need to manage an existing bucket, not just read it. Data source or import?
   **A:** Import it into a resource with an `import` block (and matching config) so Terraform manages lifecycle; a data source alone won't manage it.

## 10. Exit criteria & self-assessment

- [ ] Declared data sources and read attributes.
- [ ] Explained plan `<=` behavior.
- [ ] Built an AZ→subnet stable map.
- [ ] Fixed an empty-filter error.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 12](./day-12-functions.md) · Next: [Day 14 — Dynamic Blocks](./day-14-dynamic-blocks.md)
- Lab: [`../labs/01-s3-static-data/`](../labs/01-s3-static-data/)
