# Day 32 — Production S3

| Field | Value |
|---|---|
| **Day** | 32 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–31; AWS sandbox (or plan-only). |
| **Cost** | S3 storage is cheap; versioning stores every version; lifecycle rules control cost. |
| **Working dir** | `labs/01-s3-static-data`, `projects/01-static-site` |

## 1. Learning objectives

By the end you can:
1. Build a production-grade S3 bucket: encryption, versioning, public-access block, ownership controls.
2. Write least-privilege bucket policies (and understand when a policy is needed at all).
3. Add lifecycle rules (expire noncurrent versions, transition to cheaper storage).
4. Avoid the "public bucket" and "no versioning" mistakes.

## 2. Concept

### Production S3 checklist

| Control | Resource |
|---|---|
| Encryption at rest (SSE-S3 or KMS) | `aws_s3_bucket_server_side_encryption_configuration` |
| Versioning | `aws_s3_bucket_versioning` |
| Block all public access | `aws_s3_bucket_public_access_block` |
| Bucket owner enforced (ACLs off) | `aws_s3_bucket_ownership_controls` |
| Object ownership / logging | `aws_s3_bucket_logging` |
| Lifecycle (cost) | `aws_s3_bucket_lifecycle_configuration` |
| Least-privilege policy | `aws_s3_bucket_policy` (only when needed) |

### Hardened bucket

```hcl
resource "aws_s3_bucket" "app" {
  bucket = "myapp-prod-${var.account_id}"
}

resource "aws_s3_bucket_public_access_block" "app" {
  bucket                  = aws_s3_bucket.app.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "app" {
  bucket = aws_s3_bucket.app.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "app" {
  bucket = aws_s3_bucket.app.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"   # or "aws:kms" with a CMK
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_ownership_controls" "app" {
  bucket = aws_s3_bucket.app.id
  rule { object_ownership = "BucketOwnerEnforced" }
}
```

### Lifecycle for cost

```hcl
resource "aws_s3_bucket_lifecycle_configuration" "app" {
  bucket = aws_s3_bucket.app.id
  rule {
    id     = "expire-old-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 30 }
    abort_incomplete_multipart_upload { days_after_initiation = 7 }
  }
}
```

### Bucket policy: when you actually need one

- **Private bucket + IAM role access** → no bucket policy needed (IAM identity policy suffices).
- **CloudFront OAC** → bucket policy granting `cloudfront.amazonaws.com` with an `AWS:SourceArn` condition (see `projects/01-static-site`).
- **Cross-account** → bucket policy must also allow the external principal.
- **Block public** means a `"Principal": "*"` allow without conditions is rejected.

### Common misconceptions

- **"Public access block makes the bucket private."** It blocks public ACLs/policies; correct IAM still governs access. Good default.
- **"Encryption needs a KMS CMK always."** SSE-S3 (AES256) is fine and cheaper; use KMS when you need key control/audit/cross-account grants.
- **"Versioning alone controls cost."** Versioning retains every version; add lifecycle rules to expire noncurrent versions.

## 3. Hands-on build

Read `labs/01-s3-static-data` and `projects/01-static-site/main.tf`. Plan (no apply unless sandbox):

```bash
cd labs/01-s3-static-data
terraform init -backend=false
terraform validate
terraform plan      # review encryption, versioning, public-access block
```

Then harden further by adding ownership controls + lifecycle, and re-plan.

**Predict:** bucket `+1`, public-access-block `+1`, versioning `+1`, encryption `+1`, ownership `+1`, lifecycle `+1`. No policy unless added.

## 4. Real-time task

**Task:** Prove the bucket is private.
1. Apply in a sandbox with public-access block on.
2. `aws s3api get-public-access-block --bucket <name>` → all true.
3. Attempt an anonymous read: `curl https://<bucket>.s3.amazonaws.com/<key>` → `AccessDenied`.
4. Run `aws s3api get-bucket-versioning` → `Enabled`.

Acceptance: anonymous access denied; versioning enabled; encryption configured.

## 5. Mini-project

Production bucket with lifecycle tiers:
- Standard → IA at 30 days → Glacier IR at 90 days → expire at 365.
- Expire noncurrent versions after 30 days.
- KMS encryption with a customer-managed key + key policy allowing only the app role.
- Verify with `aws s3api get-bucket-lifecycle-configuration`.

Deliverable: lifecycle + encryption plan; document cost expectations.

## 6. Break/fix lab

**Fault:** add a bucket policy with `"Principal": "*"` and `"Action": "s3:GetObject"` on `"*"` while public-access block is on.

**Symptom:** `AccessDenied` on `PutBucketPolicy` ("public policies are blocked by the BlockPublicPolicy setting").

**Diagnosis:** the error names BlockPublicPolicy; the bucket is protected.

**Root cause:** the policy grants public access, blocked by the public-access block.

**Fix:** use CloudFront OAC with a service principal + `AWS:SourceArn` condition (private origin) instead of a public policy.

## 7. Plan reasoning

Predict: adding versioning to an existing bucket → in-place `~` (no recreate). Changing `bucket` name → `-/+` (bucket names are immutable; **dangerous** for data). Enabling public-access block → in-place. Write and verify; treat any bucket-name change as a data-migration task, not a rename.

## 8. Production notes

- **Public-access block on by default** — the #1 S3 security control.
- **Versioning + lifecycle** — protection against deletes + cost control.
- **Encryption** SSE-S3 or KMS (KMS for audit/key control); enable bucket keys to cut KMS cost.
- **Access via OAC/CloudFront** for websites; never make the bucket public.
- **Logging + Object Lock** for compliance; **MFA delete** for critical buckets.

## 9. Interview practice (answer aloud)

1. **Q:** How do you make an S3 bucket private by default?
   **A:** Enable all four public-access-block settings, use IAM roles for access, and only add bucket policies with explicit principals/conditions.
2. **Q:** SSE-S3 vs SSE-KMS?
   **A:** SSE-S3 is simple/cheap with AWS-managed keys; KMS gives key control, audit, rotation, and cross-account grants at extra cost/complexity.
3. **Q:** Why add lifecycle rules with versioning?
   **A:** Versioning keeps every version, growing cost; lifecycle expires noncurrent versions and transitions to cheaper tiers.
4. **Q:** When is a bucket policy required instead of IAM?
   **A:** Cross-account access, service principals (e.g., CloudFront OAC), and centralized/anonymous (rare, gated) access.
5. **Q (scenario):** A site behind CloudFront returns 403 from the origin. Diagnose?
   **A:** Check the OAC config and bucket policy (`AWS:SourceArn` = distribution ARN, `cloudfront.amazonaws.com` principal, `s3:GetObject`), and public-access block allowing a service-principal (non-public) policy.

## 10. Exit criteria & self-assessment

- [ ] Built a hardened bucket (block/versioning/encryption/ownership).
- [ ] Added lifecycle rules.
- [ ] Proven private access.
- [ ] Diagnosed a blocked public policy.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 31](./day-31-auto-scaling.md) · Next: [Day 33 — RDS](./day-33-rds.md)
- Lab/project: [`../labs/01-s3-static-data/`](../labs/01-s3-static-data/), [`../projects/01-static-site/`](../projects/01-static-site/)
