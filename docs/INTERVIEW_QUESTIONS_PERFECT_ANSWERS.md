# Terraform Interview Questions — Perfect Answers (Basics to Advanced)

Use this as daily interview practice. Answer aloud, then compare. Format: **direct answer -> example -> production note**.

## A. Basics (Fundamentals)

### 1) What is Terraform?
**Answer:** Terraform is an open-source Infrastructure as Code (IaC) tool by HashiCorp that lets you define infrastructure in declarative HCL, then create/update/delete it safely using an execution plan.  
**Example:** Write `.tf` for an AWS S3 bucket -> `terraform plan` shows `+` create -> `terraform apply` creates it.  
**Production note:** Terraform tracks what it created in state; always review plan before apply.

### 2) What is IaC and why use it?
**Answer:** IaC manages infrastructure using code instead of manual console steps, making environments repeatable, versioned, reviewable, and automatable.  
**Example:** Same VPC module deployed to dev/stage/prod with different tfvars.  
**Production note:** Enables PR review, audit trail (Git), drift detection, disaster recovery.

### 3) Declarative vs Imperative?
**Answer:** Declarative says *what* you want (desired end state); imperative says *how* to do it step-by-step. Terraform is declarative.  
**Example:** "I want 2 EC2 instances" (declarative) vs "run CLI to create instance 1 then 2" (imperative).  
**Production note:** Declarative makes idempotent runs easier.

### 4) What is the core Terraform workflow?
**Answer:** Write -> `terraform init` -> `terraform fmt` -> `terraform validate` -> `terraform plan` -> review -> `terraform apply` -> `terraform destroy` (when disposable).  
**Commands:**
```bash
terraform fmt -recursive
terraform init
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```
**Production note:** Save plan (`-out`) and apply the saved plan in CI.

### 5) What does `terraform init` do?
**Answer:** Initializes working directory: downloads providers/modules, configures backend, creates/updates `.terraform.lock.hcl`.  
**Example:** `terraform init -backend=false` for local validation; `terraform init -upgrade` to upgrade within constraints.  
**Production note:** Commit `.terraform.lock.hcl`; never commit `.terraform/`.

### 6) Difference between `plan` and `apply`?
**Answer:** `plan` is a read-only preview of changes (diff config vs state vs real infra). `apply` executes changes and updates state.  
**Example:** `terraform plan -out=tfplan` then `terraform apply tfplan`.  
**Production note:** In prod, humans review plan; CI applies approved plan.

### 7) What do plan symbols mean?
**Answer:** `+` create, `-` destroy, `~` update in-place, `-/+` destroy then create (replace), `+/-` create then destroy, `<=` read.  
**Example:** Changing an immutable field (e.g. RDS engine identifier in some cases) shows `-/+`.  
**Production note:** Treat any `-` or `-/+` on data stores as high risk.

### 8) What is HCL?
**Answer:** HashiCorp Configuration Language — Terraform's human-readable declarative language for resources, variables, outputs, etc.  
**Example:**
```hcl
resource "aws_s3_bucket" "logs" {
  bucket = var.bucket_name
}
```

### 9) Resource vs Data Source?
**Answer:** Resource creates/manages infrastructure (`resource`). Data source reads existing info (`data`) without managing lifecycle.  
**Example:** `data "aws_ami" "al2023" { ... }` reads AMI; `resource "aws_instance" "web" { ami = data.aws_ami.al2023.id }` creates EC2.  
**Production note:** Prefer data sources over hardcoded AMIs/IDs.

### 10) What is a provider?
**Answer:** A plugin that lets Terraform interact with an API platform (AWS, Azure, GCP, Kubernetes, etc.).  
**Example:**
```hcl
terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
}
provider "aws" { region = var.aws_region }
```
**Production note:** Pin versions; never hardcode credentials.

## B. Variables, Types, Expressions

### 11) Variable vs Local vs Output?
**Answer:** Variable = input. Local = internal computed/reused value. Output = exported value for users/modules/pipelines.  
**Example:** `variable "env"`, `local.name = "${var.project}-${var.env}"`, `output "bucket_arn" { value = aws_s3_bucket.this.arn }`.  
**Production note:** Outputs are module contract; don't expose sensitive values unnecessarily.

### 12) How do you validate variables?
**Answer:** Use `type`, `description`, and `validation` blocks.  
**Example:**
```hcl
variable "environment" {
  type = string
  validation {
    condition     = contains(["dev","staging","prod"], var.environment)
    error_message = "environment must be dev, staging, or prod."
  }
}
```
**Production note:** Fail fast before plan/apply touches real infra.

### 13) What are Terraform types?
**Answer:** Primitive: `string`, `number`, `bool`. Complex: `list(T)`, `set(T)`, `map(T)`, `object({...})`, `tuple(...)`, `any`.  
**Example:** `type = map(object({ port = number, enabled = bool }))`.

### 14) `count` vs `for_each`?
**Answer:** `count` creates N instances indexed by number (fragile when list order changes). `for_each` uses stable keys (map/set) — safer for named resources.  
**Example:** remove middle count item -> indexes shift -> unwanted replacements. `for_each` removes only that key.  
**Production note:** Prefer `for_each` for real resources.

### 15) What is `dynamic` block?
**Answer:** Generates repeated nested blocks from a collection.  
**Example:** dynamic ingress rules for security group.  
**Production note:** Use sparingly; readability matters.

### 16) What is `depends_on`?
**Answer:** Explicit dependency when Terraform can't infer from references.  
**Example:** resource needs IAM policy propagation before use.  
**Production note:** Prefer implicit dependencies via references; `depends_on` as last resort.

## C. State (Most Important)

### 17) What is Terraform state?
**Answer:** A JSON mapping between Terraform resource addresses and real infrastructure IDs/attributes/metadata. Used to calculate diffs and track ownership.  
**Command:** `terraform state list`, `terraform state show aws_s3_bucket.this`.  
**Production note:** State may contain secrets; store securely, never commit.

### 18) Why remote state?
**Answer:** For teams: shared source of truth, locking, versioning, encryption, access control.  
**Example:** AWS S3 backend + DynamoDB lock (or S3 lockfile) ; AzureRM; GCS.  
**Production note:** Separate state per environment/component to limit blast radius.

### 19) What is state locking?
**Answer:** Prevents concurrent state writes. If two applies run simultaneously without lock, state can corrupt.  
**Example:** DynamoDB lock record with Lock ID.  
**Production note:** If lock stuck after crash, confirm no active run then `terraform force-unlock <LOCK_ID>`.

### 20) How to handle state file lost?
**Answer:** Stop applies. Restore from backend versioning/backup (`terraform.tfstate.backup` or S3 version). If none, rebuild by importing resources.  
**Commands:**
```bash
terraform state pull > recovered.tfstate
terraform state list
terraform plan
```
**Production note:** Enable S3 versioning/encryption; restrict IAM.

### 21) What is drift?
**Answer:** Real infrastructure differs from Terraform config/state (usually manual console change).  
**Detect:** `terraform plan` or `terraform plan -refresh-only`.  
**Fix:** If manual change wrong -> apply code. If right -> update code to match.  
**Production note:** Restrict console write; scheduled drift detection.

### 22) `terraform import` vs `import` block?
**Answer:** Both map existing real resources into state. `import` block (TF 1.5+) is declarative/reviewable in code/plan; CLI import is imperative.  
**Example:**
```hcl
import {
  to = aws_s3_bucket.logs
  id = "my-existing-bucket"
}
```
**Production note:** After import, reconcile config until `plan` is clean.

### 23) `taint` vs `-replace`?
**Answer:** Both force recreation. `-replace` is modern, plan-time, reviewable: `terraform apply -replace=aws_instance.web`. `taint` mutates state (legacy).  
**Production note:** Use only when resource is unhealthy; understand data loss risk.

### 24) What is `moved` block?
**Answer:** Tells Terraform an address was renamed/refactored so it updates state mapping without destroy/create.  
**Example:**
```hcl
moved {
  from = aws_s3_bucket.old
  to   = module.storage.aws_s3_bucket.this
}
```
**Production note:** Essential during module refactors to avoid accidental data loss.

## D. Modules & Environments

### 25) What is a module?
**Answer:** A reusable container of Terraform resources (a folder with .tf files). Root module calls child modules.  
**Example:** `module "vpc" { source = "./modules/vpc" cidr = var.cidr }`  
**Production note:** Small, single-purpose modules; clear inputs/outputs; versioned.

### 26) Module best practices?
**Answer:** Pin versions, typed/validated variables, meaningful outputs, no hardcoded env/region/secrets, README/examples, avoid over-abstraction.  
**Production note:** A bad abstraction is worse than duplication.

### 27) Workspaces vs separate directories?
**Answer:** Workspaces share code but separate state instances; easy but risky (wrong workspace). Separate dirs/backends give stronger isolation for permissions, lifecycle, blast radius.  
**Production note:** For real prod, prefer separate state/backend per env.

### 28) How manage dev/stage/prod?
**Answer:** Same modules, different tfvars/backends and isolated state/credentials. Promote by versioned module refs, not copy-paste.  
**Production note:** Prod requires stricter approvals and least privilege.

## E. AWS / Real-World

### 29) How do you secure Terraform on AWS?
**Answer:** Use IAM roles/OIDC (no static keys), least privilege, remote state in encrypted S3 with lock, no secrets in code, SCP/guardrails, scan with tfsec/checkov.  
**Production note:** `Action:"*"` + `Resource:"*"` is a red flag except break-glass (and still audited).

### 30) How to create secure S3 with Terraform?
**Answer:** Block public access, enable versioning, SSE encryption, enforce TLS via bucket policy, access logging, lifecycle rules, tags.  
**Production note:** See `labs/01-s3-static-data` for example pattern.

### 31) What is remote backend for AWS?
**Answer:** S3 bucket for state + DynamoDB table for lock (or S3 lockfile capability depending on version/config).  
**Example:**
```hcl
terraform {
  backend "s3" {
    bucket         = "my-tf-state"
    key            = "prod/network/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "my-tf-locks"
    encrypt        = true
  }
}
```
**Production note:** Backend block cannot use variables; configure via backend config files/CI.

### 32) What happens if apply fails halfway?
**Answer:** Terraform saves successful resources in state; failed ones not recorded. Fix cause, run `plan` again, then `apply`. Import if something exists but not in state.  
**Production note:** Avoid huge blast-radius applies.

### 33) How to prevent accidental deletion of critical resource?
**Answer:** Use `lifecycle { prevent_destroy = true }` and also enforce policy/SCP/backup.  
**Production note:** `prevent_destroy` protects from Terraform destroy but not manual console deletion.

### 34) How to handle secrets in Terraform?
**Answer:** Don't hardcode. Use env vars/TF_VAR_*, secret managers (AWS Secrets Manager/SSM), mark variables `sensitive=true`, encrypt state.  
**Production note:** Sensitive hides CLI output but value may still be in state.

### 35) What is `create_before_destroy`?
**Answer:** Lifecycle setting that creates replacement before destroying old one (useful for zero-downtime where supported).  
**Example:** `lifecycle { create_before_destroy = true }` on launch template/ASG patterns.  
**Production note:** Watch dependencies/capacity/name conflicts.

## F. CI/CD, Testing, Advanced

### 36) How do you run Terraform in CI/CD?
**Answer:** PR: fmt/validate/lint/scan/plan (comment/artifact). Main merge: manual approval -> apply saved plan. Use OIDC for cloud auth.  
**Production note:** No laptop applies for shared envs; no long-lived keys.

### 37) What checks before apply?
**Answer:** `fmt -check`, `validate`, `tflint`, `checkov/tfsec`, `terraform test`, plan review (especially destroys/replacements), cost check.  
**Production note:** Validation is not permission/runtime proof.

### 38) What is `terraform test`?
**Answer:** Native Terraform test framework (`.tftest.hcl`) to assert module behavior with plan/apply runs.  
**Example:** `labs/00-local-basics/main.tftest.hcl` in this repo.  
**Command:** `terraform test`.

### 39) How to manage provider upgrades?
**Answer:** Pin constraints, upgrade in branch (`terraform init -upgrade`), review changelog/plan in non-prod, commit lock file, then promote.  
**Production note:** Never upgrade blindly in prod.

### 40) What is Terragrunt (high level)?
**Answer:** Wrapper around Terraform for DRY backend/provider config, dependency orchestration, and multi-env management.  
**Production note:** Useful at scale; adds abstraction—learn Terraform first.

## G. Real-Time Scenario Questions (Perfect Answer Pattern)

### 41) Prod DB being replaced in plan — what do you do?
**Answer:** Stop. Do not apply. Find "forces replacement" attribute. Check rename/import/version/immutable field/variable change. Restore safe config or use `moved/import/prevent_destroy`. Take snapshot if replacement truly intended.  
**Prevention:** `prevent_destroy`, PR plan review, pinned versions.

### 42) "Error acquiring state lock" in pipeline.
**Answer:** Check if another run is active. If stale (crashed runner), `terraform force-unlock <ID>` after confirmation. Run `plan` to check partial state.  
**Prevention:** CI concurrency control, one state writer.

### 43) Someone deleted resource manually.
**Answer:** Run `plan` (shows recreate). Confirm intent. Re-apply to recreate OR remove from code if decommissioned. Investigate via audit logs.  
**Prevention:** restrict console writes, drift detection.

### 44) Need to rename resource without downtime/recreate.
**Answer:** Add `moved` block from old address to new, run plan (should be no-op).  
**Example:** see Q24.

### 45) Need to manage existing manually-created resource.
**Answer:** Add resource block matching real config, import (`import` block or `terraform import`), run plan, reconcile arguments until no diff.  
**Production note:** Don't apply until plan is clean.

### 46) How to reduce blast radius?
**Answer:** Split state by env/component, separate IAM roles/accounts, small modules, PR reviews, policy checks.  
**Example:** network state separate from app state.

### 47) How do you handle multi-cloud with Terraform?
**Answer:** Use separate providers and usually separate state/pipelines per cloud. Reuse concepts (naming/tagging/CI) but don't force fake abstraction over different APIs.  
**Production note:** Multi-provider in one root is possible but increases blast radius/complexity.

### 48) `terraform validate` passed but apply failed — why?
**Answer:** Validate checks syntax/config consistency only. Apply can fail due to IAM permissions, missing API enablement, quotas, wrong region/account, runtime constraints, or service-side validation.  
**Example:** missing `ec2:CreateVpc` permission.

### 49) How to do zero-downtime deploy?
**Answer:** Use patterns like `create_before_destroy`, blue/green, rolling ASG/ECS deployments, immutable artifacts, health checks, and weighted DNS/LB.  
**Production note:** Requires app-level readiness too.

### 50) What would you check in Terraform PR review?
**Answer:** Plan diff (destroy/replace), security (public access/IAM wildcards/encryption), state impact, variable validation, naming/tags, cost, module version pins, tests/lint/scan results, rollback plan.  
**Production note:** "No destroy on prod data" is a hard gate.

---
## Practice tip
Pick 5 random questions daily. For each, give: definition + command/example + real-world risk + prevention.
