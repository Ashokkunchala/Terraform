# Real-Time Interview Scenarios (Live Examples) — Do These While Practicing

Use these as hands-on interview drills. For every scenario: **predict -> check plan -> answer with evidence -> give safe fix -> prevention**.

Answer pattern (say aloud): **Situation -> Risk -> What I check -> Safe fix -> How I prevent**.

---

## 1) Rename / Move / "Don't lose the resource" (MOST ASKED)

### S1.1 — You renamed the Terraform resource block name. Plan wants to destroy & recreate. You must not lose the resource.
**Example:** 
```hcl
# BEFORE
resource "aws_s3_bucket" "old_name" {
  bucket = "myapp-prod-logs"
}

# AFTER (you renamed only the Terraform address/label)
resource "aws_s3_bucket" "logs" {
  bucket = "myapp-prod-logs"
}
```
**What happens:** `terraform plan` shows `- aws_s3_bucket.old_name` and `+ aws_s3_bucket.logs` (destroy/create) because Terraform address changed.
**Risk:** Deletes real bucket/data.
**Best real-time fix (no recreation):** add a `moved` block, then plan/apply.
```hcl
moved {
  from = aws_s3_bucket.old_name
  to   = aws_s3_bucket.logs
}

resource "aws_s3_bucket" "logs" {
  bucket = "myapp-prod-logs"
}
```
**Commands:**
```bash
terraform fmt -recursive
terraform plan    # MUST show: "has moved to" / no destroy-create
terraform apply
```
**Expected plan:** `# aws_s3_bucket.old_name has moved to aws_s3_bucket.logs` (no `-` / `+`).
**Prevention:** Use `moved` blocks for any refactor/rename; review plan for destroys; `prevent_destroy` on critical data resources.
**Interview answer (perfect):** "Renaming the Terraform address is not the same as renaming the real resource. Terraform will treat it as delete+create. I would stop, add a `moved` block mapping old address to new, run `terraform plan` to confirm no destroy/recreate, then apply. For critical resources I also use `prevent_destroy` lifecycle."

### S1.2 — You changed the real cloud resource name (immutable field). Plan shows replacement.
**Example:**
```hcl
resource "aws_s3_bucket" "logs" {
  bucket = "myapp-prod-logs-v2"   # changed from myapp-prod-logs
}
```
**What happens:** S3 bucket name is immutable. Plan shows `-/+` forced replacement.
**Risk:** New bucket created, old bucket destroyed (data loss).
**Best real-time fix:** You CANNOT in-place rename an S3 bucket. Safe migration:
1. Create new bucket (new resource/name) in parallel.
2. Copy data (`aws s3 sync s3://old s3://new`), verify.
3. Update app/IAM/policies/DNS references to new bucket.
4. Keep old bucket until verified; then destroy old with approval.
**Production note:** Use `lifecycle { prevent_destroy = true }` on the old bucket during migration.
**Interview answer:** "I would check plan for `forces replacement`. Since S3 bucket names are immutable, I can't rename in place. I'd do blue/green migration: create new bucket, sync data, switch consumers, verify, then decommission old. I would never apply a replacement on a data bucket without backup/migration."

### S1.3 — You changed only the AWS "Name" tag. Is it safe?
**Example:**
```hcl
tags = { Name = "web-server-01-new" }  # was web-server-01
```
**What happens:** Tag update is usually in-place (`~`), no recreation.
**Best action:** `terraform plan` — confirm `~` update in-place, not `-/+`. Apply.
**Interview answer:** "A tag change is normally non-destructive in-place update. I still confirm in plan there is no replacement."

### S1.4 — Rename a resource inside a module (moved across module).
```hcl
moved {
  from = aws_iam_role.lambda
  to   = module.iam.aws_iam_role.lambda
}
```
**Use when:** refactoring flat code into modules.
**Verify:** plan shows moved only, no destroy/create.

### S1.5 — Rename when using `count` index (dangerous).
**Example:** list `["a","b","c"]` remove `"a"` -> indexes shift; b becomes [0], c becomes [1] => Terraform may destroy/recreate wrong resources.
**Best fix:** migrate to `for_each` with stable keys and use `moved` blocks for each index->key mapping.
```hcl
moved { from = aws_instance.web[0] to = aws_instance.web["a"] }
moved { from = aws_instance.web[1] to = aws_instance.web["b"] }
```
**Interview answer:** "count is index-based and causes address shifts. For named resources I use for_each with stable keys. When migrating, I add moved blocks per instance to preserve state mapping."

---

## 2) State Problems (Real-time)

### S2.1 — "Error acquiring the state lock"
**Cause:** previous run crashed or parallel run.
**Check:** who holds lock (lock info), is CI still running?
**Fix:** confirm no active run -> `terraform force-unlock <LOCK_ID>` -> `terraform plan`.
**Never:** don't use `-lock=false` on shared state; don't unlock blindly.

### S2.2 — State deleted / corrupted
**Fix:** stop applies; restore from S3 versioning / `terraform.tfstate.backup`; `terraform state pull`; `terraform plan`. If no backup: import critical resources.
**Prevention:** versioned encrypted backend, restricted IAM, no manual state edits.

### S2.3 — Resource exists in cloud but not in state
**Symptom:** plan wants to create existing resource (or "already exists" on apply).
**Fix:** import.
```bash
terraform import aws_s3_bucket.logs myapp-prod-logs
# or use import block (TF 1.5+)
```
Then `terraform plan` and reconcile config until clean.

### S2.4 — Someone manually changed infra (drift)
**Check:** `terraform plan -refresh-only`.
**Fix:** if wrong change -> apply Terraform. If right change -> update code. 
**Prevention:** no console write access; drift detection.

### S2.5 — Remove resource from Terraform but keep it running in cloud
**Command:** `terraform state rm aws_s3_bucket.logs` (removes from state only).
**Use carefully:** Terraform stops managing it; resource remains.
**Interview answer:** "state rm detaches from state without destroying real resource. I use it when ownership moves to another stack, after confirming."

---

## 3) Plan/Apply Safety

### S3.1 — Plan shows unexpected `-/+` on DB
**Do not apply.** Check "forces replacement" attribute. Common causes: immutable field change, renamed address without moved, AMI lookup changed, provider upgrade.
**Fix:** moved block / pin AMI / revert change / migration plan with snapshot.

### S3.2 — Apply failed halfway
**Fix:** read error, check state (`terraform state list`), fix cause, run plan again, apply again. Import if created but untracked.

### S3.3 — `prevent_destroy` saved a prod resource
```hcl
lifecycle {
  prevent_destroy = true
}
```
Use for RDS, S3 state buckets, critical data stores.

### S3.4 — Need to force-recreate one bad EC2 instance
```bash
terraform apply -replace="aws_instance.web[0]"
```
Prefer over `taint`. Review plan first.

### S3.5 — `terraform validate` passes but apply fails
**Reason:** validate checks syntax/internal refs only. Apply fails on IAM, quotas, API not enabled, wrong account, provider-side rules.

---

## 4) Variables / Code Quality

### S4.1 — Wrong value passed (env=qa)
**Fix:** validation block.
```hcl
validation {
  condition     = contains(["dev","staging","prod"], var.environment)
  error_message = "environment must be dev, staging, or prod."
}
```

### S4.2 — Secret in tfvars/code
**Fix:** remove from code, rotate secret, use Secrets Manager/SSM/env var/TF_VAR_, mark sensitive. Remember state may still contain it.

### S4.3 — Hardcoded region/account
**Fix:** variables + provider config; `allowed_account_ids` in AWS provider.

---

## 5) for_each / count / Dependencies

### S5.1 — Added item in middle of count list caused replacements
**Fix:** use `for_each` with stable keys. Migrate with `moved`.

### S5.2 — Duplicate key in for_each
**Error:** duplicate object key. Fix data source/input to unique keys (`toset`, unique map key).

### S5.3 — Hidden dependency (resource created before IAM ready)
**Fix:** implicit reference first; if needed `depends_on`. Also consider retry/policy propagation awareness.

### S5.4 — Cycle error
**Check:** `terraform graph`. Break circular refs.

---

## 6) Modules / Environments

### S6.1 — Need same infra in dev/stage/prod
**Best:** same versioned modules, separate root/state/backend/tfvars per env. No shared prod state.

### S6.2 — Module output changed and broke callers
**Fix:** stable output contract, semantic versioning, deprecation notes.

### S6.3 — Wrong workspace applied to prod
**Prevention:** separate dirs/backends for prod, CI environment guards, account restrictions.

---

## 7) CI/CD / Security (Real-time)

### S7.1 — CI can't assume AWS role
**Check:** OIDC trust policy audience/subject (repo, branch, environment), role permissions, aws-actions/configure-aws-credentials.
**Fix:** correct trust condition; least-privilege role.

### S7.2 — PR plan shows destroy in prod
**Action:** block merge, investigate. Require human approval; policy check (conftest/OPA/Sentinel/checkov).

### S7.3 — Public S3 found
**Fix:** `aws_s3_bucket_public_access_block` all true, private ACL/policy, encryption, versioning, TLS-only policy.

### S7.4 — Provider upgrade broke plan
**Fix:** pin versions, read changelog, `init -upgrade` in branch, run plan in non-prod, commit lock file.

---

## 8) AWS Real-Time Scenarios

### S8.1 — EC2 unreachable after apply
**Check:** SG inbound/outbound, NACL, route table (IGW/NAT), public IP, user-data, instance state, health checks.

### S8.2 — ALB returns 503
**Check:** target group health, SG allows ALB->target port, health check path, app listening, subnet routing.

### S8.3 — RDS can't connect from app
**Check:** SG allows app SG to 5432/3306, subnets, DB publicly_accessible=false, endpoint/port, creds in Secrets Manager.

### S8.4 — Terraform created resources in wrong region
**Check:** provider region/alias, backend region, vars, `aws sts get-caller-identity`.
**Fix:** explicit var region, allowed accounts, CI env validation.

### S8.5 — Duplicate resource "already exists"
**Fix:** import existing or remove duplicate manually (carefully) after confirming owner; prevent with unique naming + state discipline.

---

## 9) Quick drill set (do daily, 5 min each)
1. Rename TF address safely (`moved` block).
2. Explain immutable name replacement and migration.
3. Recover from state lock.
4. Import manually created resource.
5. Fix count->for_each without replacement.
6. Handle drift (console change).
7. Debug AccessDenied in CI.
8. Stop accidental DB destroy (`prevent_destroy` + plan review).
9. Split state for blast radius.
10. Review a risky plan.

## Commands to memorize
```bash
terraform fmt -recursive
terraform init
terraform validate
terraform plan -out=tfplan
terraform show tfplan
terraform apply tfplan
terraform plan -refresh-only
terraform state list
terraform state show <addr>
terraform state mv <old> <new>
terraform state rm <addr>
terraform import <addr> <id>
terraform apply -replace="<addr>"
terraform force-unlock <LOCK_ID>
```
