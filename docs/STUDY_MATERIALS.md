# Study Materials (Curated) — Terraform Basics to Advanced

Use official docs as source of truth. This repo gives you notes, practicals, labs, scenarios, and interview prep.

## Official (must-read)
- Terraform docs (home): https://developer.hashicorp.com/terraform/docs
- Install Terraform: https://developer.hashicorp.com/terraform/install
- Terraform language (HCL): https://developer.hashicorp.com/terraform/language
- CLI commands: https://developer.hashicorp.com/terraform/cli/commands
- Providers: https://developer.hashicorp.com/terraform/language/providers
- Variables/outputs: https://developer.hashicorp.com/terraform/language/values
- State: https://developer.hashicorp.com/terraform/language/state
- Remote state backends: https://developer.hashicorp.com/terraform/language/backend
- S3 backend: https://developer.hashicorp.com/terraform/language/backend/s3
- Modules: https://developer.hashicorp.com/terraform/language/modules
- Import: https://developer.hashicorp.com/terraform/language/import
- Moved blocks: https://developer.hashicorp.com/terraform/language/moved
- Terraform test: https://developer.hashicorp.com/terraform/language/tests
- Workspaces: https://developer.hashicorp.com/terraform/cli/workspaces

## AWS provider (reference)
- AWS provider docs: https://registry.terraform.io/providers/hashicorp/aws/latest/docs
- AWS provider auth: https://registry.terraform.io/providers/hashicorp/aws/latest/docs#authentication-and-configuration

## Azure / GCP (multi-cloud)
- AzureRM provider: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs
- Google provider: https://registry.terraform.io/providers/hashicorp/google/latest/docs
- Auth best practice: use OIDC/workload identity federation in CI (no long-lived keys).

## Quality & security tools
- TFLint: https://github.com/terraform-linters/tflint
- Checkov: https://www.checkov.io/
- Trivy (config scan): https://aquasecurity.github.io/trivy/
- Infracost: https://www.infracost.io/

## How to study (use with this repo)
1. Read concept in `notes/README.md`.
2. Read matching day lesson in `days/`.
3. Run practical in `practicals/` (local, safe).
4. Run lab/project (sandbox only for cloud).
5. Do 1 scenario from `docs/REAL_WORLD_SCENARIOS.md`.
6. Answer 5 questions from `docs/INTERVIEW_QUESTIONS_PERFECT_ANSWERS.md`.
7. Log in `docs/DAILY_TRACKER.md` and update progress script.

## Suggested external hands-on (free/official)
- HashiCorp Terraform tutorials: https://developer.hashicorp.com/terraform/tutorials
- AWS Terraform tutorials: https://developer.hashicorp.com/terraform/tutorials/aws-get-started
