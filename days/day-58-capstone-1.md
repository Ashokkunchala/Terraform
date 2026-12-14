# Day 58 — Capstone 1: Platform Foundations + Static Site

| Field | Value |
|---|---|
| **Day** | 58 / 60 |
| **Level** | L5 — Capstone |
| **Time** | 90–120 min |
| **Prerequisites** | Days 01–57. |
| **Cost** | S3 + CloudFront (cheap); destroy after. |
| **Working dir** | `projects/01-static-site` + `projects/00-state-bootstrap` |

## 1. Learning objectives

Demonstrate end-to-end mastery by shipping a **production-grade static site platform**:
1. Remote state bootstrap (versioned, encrypted, locked).
2. Private S3 origin + CloudFront OAC + ACM (us-east-1) + Route 53 alias.
3. Tags, logging, and a clean `plan`/`apply`/`destroy`.
4. Documented architecture + cost + decisions.

## 2. Concept (what "done" looks like)

```
Route 53 (alias) → CloudFront (custom domain, ACM us-east-1)
                        │  OAC
                        ▼
                   S3 (private, versioned, encrypted, public-blocked)
```

Controls to prove:
- **State**: `projects/00-state-bootstrap` — S3 versioning + SSE + public-block + locking (`use_lockfile`).
- **Private origin**: block public access; CloudFront OAC policy only.
- **TLS**: ACM in us-east-1, DNS-validated; distribution `aliases`.
- **DNS**: A-alias at the apex/subdomain → CloudFront (`Z2FDTNDATAQYW2`).
- **Tags**: `default_tags`/`project`,`environment`,`owner`.
- **Logs**: CloudFront standard logs (optional) with a bucket+retention.

This mirrors `projects/01-static-site` in the repo.

## 3. Hands-on build

```bash
# 1) Bootstrap remote state (once)
cd projects/00-state-bootstrap
terraform init
terraform apply -auto-approve

# 2) Configure static-site backend (edit backend to the bootstrapped bucket)
cd ../01-static-site
terraform init
terraform validate
terraform plan
terraform apply -auto-approve
```

Then upload content:
```bash
aws s3 cp index.html "s3://$(terraform output -raw bucket_name)/index.html"
```

**Predict:** S3 bucket (private), CloudFront distribution, OAC, bucket policy, optional DNS/ACM. Cost mainly CloudFront requests + tiny storage.

## 4. Real-time task (capstone verification)

Verify the whole path:
1. `curl -I https://<domain>` → `200`, valid TLS (if DNS configured).
2. `aws s3api get-public-access-block --bucket <bucket>` → all four `true`.
3. `aws cloudfront get-distribution --id <id>` → OAC + alias present.
4. Confirm state is in S3 (not local) with locking enabled.
5. Tear down: `terraform destroy` (static-site) then verify the bucket is empty/removed; keep bootstrap or destroy separately.

Acceptance: HTTPS serves from a **private** bucket; state is remote+locked; clean teardown.

## 5. Mini-project (deliverable)

Write `projects/01-static-site/README.md`:
- Architecture diagram (ASCII), inputs/outputs, cost estimate, decisions (OAC vs public, ACM region), teardown steps, and how state is bootstrapped.

Deliverable: runnable project + README + passing `fmt`/`validate`.

## 6. Break/fix lab

**Fault:** CloudFront returns 403 from S3 even though the bucket "looks right."

**Symptom:** `AccessDenied`/403 on requests.

**Diagnosis:** verify **OAC** is used (not OAI), the bucket policy allows `cloudfront.amazonaws.com` with `AWS:SourceArn` = the distribution ARN, public access is blocked, and the object key exists.

**Root cause:** wrong/missing bucket policy principal or OAI mismatch.

**Fix:** attach the OAC bucket policy scoped to the distribution ARN; ensure the origin access control is configured on the origin; retry invalidation.

## 7. Plan reasoning

Predict: first apply → bucket, distribution (slow, ~minutes to deploy), OAC, policy. Changing the alias/domain updates the distribution in place. Changing OAC→OAI forces origin updates; avoid mixing. Destroy removes the distribution only after it's disabled (CloudFront can take time). Write predictions.

## 8. Production notes

- **Private origin + OAC**; never public-read S3 for a CDN site.
- **ACM us-east-1** for CloudFront; DNS validation.
- **Remote state** before real use; lock + versioning.
- **Cost**: CloudFront + requests; set log retention if logging.
- **Teardown**: CloudFront disable/delete is slow — plan for it.

## 9. Interview practice (answer aloud)

1. **Q:** How do you serve a private S3 site through CloudFront securely?
   **A:** Block public access, use CloudFront OAC with a bucket policy scoped to the distribution ARN; no public-read.
2. **Q:** Why CloudFront + S3 instead of public S3 website hosting?
   **A:** Private origin, TLS, caching, custom domain, WAF/geo options, and no public bucket.
3. **Q:** Where does the ACM cert live and why?
   **A:** us-east-1, because CloudFront is global and only reads us-east-1 ACM certs.
4. **Q:** How is state protected here?
   **A:** S3 bucket (versioned, SSE, public-block) + locking, bootstrapped separately.
5. **Q (scenario):** CloudFront 403 after deploy. First checks?
   **A:** OAC configured + bucket policy principal/distribution ARN, public access blocked, object exists, and invalidation issued.

## 10. Exit criteria & self-assessment

- [ ] Bootstrapped remote state.
- [ ] Deployed private S3 + CloudFront + (optional) DNS/TLS.
- [ ] Verified HTTPS + private bucket.
- [ ] Documented architecture/cost.
- [ ] Destroyed cleanly.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 57](./day-57-production-code-review.md) · Next: [Day 59 — Capstone 2](./day-59-capstone-2.md)
- Reference: [`../projects/01-static-site/`](../projects/01-static-site/), [`../projects/00-state-bootstrap/`](../projects/00-state-bootstrap/)
