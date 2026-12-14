# Day 17 — Remote State

| Field | Value |
|---|---|
| **Day** | 17 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Day 16; AWS account (for the real backend) — or follow the plan-only path. |
| **Cost** | Low — S3 storage/requests are cheap; versioning adds stored object versions. |
| **Working dir** | `projects/00-state-bootstrap` |

## 1. Learning objectives

By the end you can:
1. Configure a remote backend (`s3`) with encryption, versioning, and locking.
2. Explain the state bootstrap "chicken-and-egg" problem and why the bucket is created separately.
3. Use S3-native locking (`use_lockfile = true`) versus DynamoDB locking.
4. Migrate local state to remote state safely with `init -migrate-state`.

## 2. Concept

### Why remote state

Local state doesn't work for teams: it's on one laptop, unlocked, unversioned, and easy to lose. Remote backends give:
- **Shared** state accessible to CI and teammates.
- **Locking** to prevent concurrent corruption.
- **Versioning** for rollback.
- **Encryption** at rest.
- **Access control** via IAM.

### Backend block (cannot use variables)

```hcl
terraform {
  backend "s3" {
    bucket       = "myorg-tfstate-prod"
    key          = "ecs-platform/dev/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
```

**Key rule:** backend configuration cannot reference variables/locals. Values are literals, or supplied at init with `-backend-config` (partial config):

```hcl
terraform {
  backend "s3" {}
}
```

```bash
terraform init \
  -backend-config="bucket=myorg-tfstate-prod" \
  -backend-config="key=app/dev/terraform.tfstate" \
  -backend-config="region=us-east-1" \
  -backend-config="use_lockfile=true"
```

### The bootstrap problem

The state bucket must exist **before** you can configure the backend that stores state **in** the bucket. So the bucket is created by a **separate root** with **local** state (or a one-time manual create). That is exactly what `projects/00-state-bootstrap` does.

### Locking options (S3)

| Method | How | Notes |
|---|---|---|
| S3 native lockfile (`use_lockfile = true`) | Terraform writes a `.tflock` object via S3 conditional writes | Requires Terraform ≥ 1.10; no DynamoDB table needed |
| DynamoDB table (`dynamodb_table = "..."`) | Conditional writes to a table | Legacy, widely used; still valid |

The repo's bootstrap emits `use_lockfile = true` (modern). If your Terraform is older than 1.10, use a DynamoDB table instead.

### Migration

```bash
# from a root currently using local state, after adding the backend block:
terraform init -migrate-state
# Terraform prompts to copy local state to the remote backend.
```

`-migrate-state` copies; `-reconfigure` changes backend without migrating (dangerous if you point at an empty/new backend — you'd "lose" state, though it still exists).

### Common misconceptions

- **"Backends can use variables."** No — literal or `-backend-config` only.
- **"Remote state is automatically secure."** No — you must enable encryption, versioning, public-access block, and least-privilege IAM.
- **"DynamoDB is required for locking."** Not since Terraform 1.10; S3 native lockfile works.

## 3. Hands-on build

Inspect and plan the bootstrap (creates real, low-cost resources only if you apply):

```bash
cd projects/00-state-bootstrap
terraform init -backend=false
terraform validate
terraform plan -var="bucket_name=REPLACE-with-globally-unique-name"
```

`main.tf` creates:
- `aws_s3_bucket.state` (versioned, SSE-AES256, public-access blocked),
- outputs `bucket_name` and a copy-paste `backend_example` with `use_lockfile = true`.

**Predict:** 4 resources (bucket + versioning + public-access-block + SSE config), 1 output block with 2 outputs. No bucket policy resource here (state bucket access is via IAM, not a public policy).

If applying (sandbox only): `terraform apply -var="bucket_name=<unique>"`, then copy the `backend_example` output into a consumer root.

## 4. Real-time task

**Task:** Migrate a lab from local to remote state.
1. Use `labs/00-local-basics` after a local `apply`.
2. Add a partial backend and init with `-backend-config` pointing to your bootstrap bucket and a unique `key`.
3. Run `terraform init -migrate-state`, accept the copy.
4. Confirm: `terraform state list` still shows resources; the local `terraform.tfstate` is now empty/removed.
5. Delete nothing from the bucket; verify the object exists with `aws s3 ls s3://<bucket>/<key>`.

Acceptance: state moved to S3, resources still tracked, lockfile object appears during a concurrent run.

## 5. Mini-project

Create a consumer root `projects/00b-consumer/`:
- `backend "s3" {}` partial config.
- A single `terraform_data`.
- `init -backend-config=...` against your bootstrap bucket with `key=consumer/dev/terraform.tfstate`.
- Apply, then run two applies in parallel (two terminals) to observe the **lock** (second waits or errors with lock timeout).

Deliverable: proof of locking (`-lock-timeout` behavior) and separate state keys per environment.

## 6. Break/fix lab

**Fault:** put `bucket = var.bucket_name` inside the `backend` block.

**Symptom:** `Variables not allowed` / `Invalid backend configuration` during `terraform init`.

**Diagnosis:** read the error at init; note "Variables may not be used here."

**Root cause:** backend blocks are evaluated before variables exist; only literals/`-backend-config` are allowed.

**Fix:** hardcode the value or use `-backend-config`. Re-init.

## 7. Plan reasoning

Predict: after adding the backend and `init -migrate-state`, `plan` shows **no changes** (state moved, resources unchanged). If you instead use `-reconfigure` to a new empty backend, `plan` shows creates (Terraform forgot) — a classic mistake. Write both predictions.

## 8. Production notes

- **One bucket, many keys** — isolate state by environment/component (`app/dev/…`, `app/prod/…`).
- **Enable block public access, versioning, SSE, and deny-insecure-transport** on the state bucket.
- **Least-privilege IAM** — CI roles should access only their state key prefix.
- **No DynamoDB needed on TF ≥ 1.10** — use `use_lockfile = true`; cheaper and simpler.
- **Cost**: storage + requests are negligible, but many state versions add up; add a lifecycle rule to expire old noncurrent versions if needed.

## 9. Interview practice (answer aloud)

1. **Q:** Why can't backend config use variables?
   **A:** The backend is initialized before the config is fully evaluated; use literals or `-backend-config`.
2. **Q:** How does S3 state locking work today?
   **A:** With `use_lockfile = true`, Terraform uses S3 conditional writes to create a `.tflock` object; older setups used a DynamoDB table.
3. **Q:** Why is a separate bootstrap root needed?
   **A:** The bucket storing state must exist before the backend can use it — chicken-and-egg; bootstrap it separately.
4. **Q:** `-migrate-state` vs `-reconfigure`?
   **A:** `-migrate-state` copies existing state to the new backend; `-reconfigure` just reconfigures (pointing at an empty backend effectively "loses" tracking).
5. **Q (scenario):** Two engineers apply simultaneously. Without locking, what happens and how do you prevent it?
   **A:** Concurrent writes can corrupt/overwrite state, causing lost or duplicated tracking. Prevent with a locked remote backend and `-lock-timeout`; investigate a stuck lock rather than force-unlocking blindly.

## 10. Exit criteria & self-assessment

- [ ] Configured an S3 backend with encryption + locking.
- [ ] Explained the bootstrap problem.
- [ ] Migrated local → remote state.
- [ ] Demonstrated locking.
- [ ] Verified cleanup/cost (state bucket retained intentionally).

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 16](./day-16-state-fundamentals.md) · Next: [Day 18 — State Operations](./day-18-state-operations.md)
- Project: [`../projects/00-state-bootstrap/`](../projects/00-state-bootstrap/)
