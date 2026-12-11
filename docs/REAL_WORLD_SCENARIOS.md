# Real-World Terraform Scenarios (Production) — Troubleshooting Playbook

Use these to practice real DevOps incidents. Answer format: **Symptom -> Evidence -> Likely cause -> Safe fix -> Prevention -> Verify**.

## A. State & Locking

### S1. "Error acquiring the state lock"
- **Symptom:** `Error acquiring the state lock` with Lock ID / who/when.
- **Evidence:** check CI running; `terraform force-unlock -help` (do NOT run blindly); backend lock (DynamoDB item / S3 lock object).
- **Cause:** previous run crashed or parallel run.
- **Safe fix:** confirm no active run -> `terraform force-unlock <LOCK_ID>` -> `terraform plan` to assess partial apply.
- **Prevention:** one pipeline run per state (concurrency group), remote backend locking, no local applies to shared state.
- **Verify:** plan is clean/expected; lock released.

### S2. State file lost/corrupted
- **Symptom:** missing/corrupt state; plan wants to create everything.
- **Evidence:** S3 version history / local `terraform.tfstate.backup`; `terraform state pull`.
- **Cause:** deleted backend object, bad manual edit, failed migration.
- **Safe fix:** STOP applies; restore last good version (S3 versioning) or backup; `terraform state pull > recovered.tfstate`; `terraform plan`.
- **If no backup:** `terraform import` resources starting with critical ones until plan clean.
- **Prevention:** S3 versioning + encryption + tight IAM + no manual state edits + `prevent_destroy` on critical state bucket.
- **Verify:** `terraform plan` shows no unexpected changes.

### S3. Two engineers applied at same time (state race)
- **Symptom:** "already exists", duplicate resources, drift.
- **Cause:** no locking or lock bypassed.
- **Safe fix:** pick source of truth; import/ rm duplicates; reconcile.
- **Prevention:** mandatory remote lock, CI-only applies, `-lock=true` (default).

### S4. Resource exists but Terraform wants to create it
- **Symptom:** plan shows `+` for existing resource.
- **Cause:** not in state (created manually / state lost / wrong workspace).
- **Safe fix:** `terraform import <addr> <id>` or `import {}` block; then plan until no diff.
- **Prevention:** all infra via TF; PR reviews; drift detection.

## B. Plan/Apply surprises

### S5. Plan wants to destroy/recreate production DB (unexpected -/+)
- **Symptom:** `-/+` on RDS/DB.
- **Evidence:** `terraform plan` shows "forces replacement" attribute; check changed args (engine_version, identifier, subnet_group, storage_encrypted), renamed address, provider upgrade, changed `count` key.
- **Safe fix:** DO NOT APPLY. Revert breaking change; use `moved` block for renames; pin AMI/versions; for intended replacement use snapshot/backup + maintenance window.
- **Prevention:** `lifecycle { prevent_destroy = true }` for DB; PR plan review; alerts on destroy.
- **Verify:** plan shows no replacement.

### S6. "Provider produced inconsistent result after apply" / partial failure
- **Symptom:** apply fails mid-way; some resources created.
- **Evidence:** error message, `terraform state list`, cloud console/CLI.
- **Safe fix:** fix root cause (permissions, quota, bad param); re-run `plan` then `apply` (TF continues from state). If resource created but not in state, import.
- **Prevention:** small changes, plan review, quotas, idempotent configs.

### S7. Drift: someone changed console manually
- **Symptom:** plan shows `~` reverting manual change.
- **Evidence:** `terraform plan -refresh-only`; CloudTrail/audit logs.
- **Safe fix:** if change was wrong -> apply to revert. If change was right -> codify in TF and apply.
- **Prevention:** restrict console write access; drift detection scheduled plan; alert on changes.

### S8. "Resource already exists" on create
- **Cause:** name collision, previously created outside TF, or partial previous apply.
- **Fix:** import existing into state OR rename resource; remove orphan if safe.

## C. Auth / Permissions / CI

### S9. CI: "AccessDenied" / "Unauthorized" but works locally
- **Evidence:** which identity CI uses (role/service account), trust policy/OIDC claims, region/account/project.
- **Cause:** CI role missing permission; wrong account; missing OIDC condition; wrong backend permissions.
- **Fix:** least-privilege policy for exact actions; correct trust (repo/env/branch); separate plan vs apply roles.
- **Prevention:** OIDC (no static keys), plan role read-only + apply role scoped, terraform validate != permission test.

### S10. Wrong account/subscription/project targeted
- **Symptom:** plan shows unexpected account IDs / wrong region.
- **Evidence:** `aws sts get-caller-identity`; provider `region`; backend config.
- **Fix:** explicit provider config via variables; CI env guards; allowed_account_ids.
- **Prevention:** provider `allowed_account_ids` (AWS), explicit project/subscription vars.

### S11. Provider/API not enabled / version mismatch
- **Symptom:** "API not enabled" (GCP) / unsupported argument.
- **Fix:** enable API; pin provider version; `terraform init -upgrade` in controlled PR; read changelog.

## D. Dependencies / Performance

### S12. Cycle error in graph
- **Fix:** `terraform graph`; remove circular references; use `depends_on` correctly; split resources.

### S13. Slow/huge plan
- **Cause:** too many resources in one state; too many data sources; API throttling.
- **Fix:** split state by component; use `-refresh=false` cautiously; `-target` only for emergency; cache providers.
- **Prevention:** small blast-radius states.

### S14. for_each key change caused mass replace
- **Symptom:** many `-/+` after refactor.
- **Cause:** used unstable keys (index) or renamed keys.
- **Fix:** use stable unique keys; use `moved` blocks to map old->new addresses.
- **Prevention:** prefer `for_each` with stable map keys.

## E. Networking / Real AWS

### S15. EC2/ALB health checks failing after apply
- **Evidence:** SG rules, NACL, subnet routes, target group health, user-data logs.
- **Fix:** allow SG from ALB to instances on app port; ensure health check path/port; ensure NAT/IGW routes.

### S16. S3 bucket public unexpectedly / security finding
- **Fix:** enable `aws_s3_bucket_public_access_block` (all 4 true), bucket policy deny non-TLS, encryption, versioning; no public ACL.
- **Prevention:** SCP/policy-as-code, checkov/tfsec.

### S17. RDS storage full / connection exhaustion (ops)
- **Fix (TF):** set `max_allocated_storage`, right instance class, parameter group, alarms; Multi-AZ.
- **Note:** apply changes in window; some changes cause replacement.

## F. Safe change patterns (real-world)
- **Rename resource:** add `moved { from = old.addr  to = new.addr }` then plan (should show no changes).
- **Import manual resource:** write config -> `import` block -> plan -> reconcile until clean.
- **Blue/green:** `create_before_destroy` lifecycle or weighted routing; never in-place for critical.
- **Secrets rotation:** store in Secrets Manager/SSM, reference via data source (mark sensitive), rotate outside TF state when possible.

## Quick diagnostic commands
```bash
terraform version && terraform providers
terraform fmt -check -recursive
terraform validate
terraform plan
terraform plan -refresh-only
terraform state list
terraform state show <addr>
terraform graph
TF_LOG=DEBUG terraform plan 2> debug.log   # NEVER share logs with secrets
aws sts get-caller-identity                  # AWS identity check
az account show                              # Azure
gcloud config get-value project              # GCP
```
