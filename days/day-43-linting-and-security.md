# Day 43 — Linting and Security Scanning

| Field | Value |
|---|---|
| **Day** | 43 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Day 41; CI. |
| **Cost** | All tools are free/open-source; no AWS spend. |
| **Working dir** | repo root / `.github/workflows/` |

## 1. Learning objectives

By the end you can:
1. Run `tflint`, `checkov` (or `trivy`), and `terraform fmt`/`validate` as a layered gate.
2. Triage findings by severity and decide fix vs accepted-exception (with rationale).
3. Move CI from soft-fail to enforced for the checks that matter.
4. Explain the difference between `validate`, `tflint`, and a security scanner.

## 2. Concept

### The layers

| Tool | Catches | Not for |
|---|---|---|
| `terraform fmt -check` | formatting | logic/security |
| `terraform validate` | syntax, types, provider schema | best practices/security |
| `tflint` | provider-aware lint (deprecated args, invalid instance types, naming) | deep security |
| `checkov` / `trivy` | security misconfig (public buckets, open SGs, no encryption, missing tags) | logic |
| `terraform test` | behavior | security |

They are complementary — run all four in CI.

### tflint

```bash
tflint --init
tflint --recursive
```

```hcl
# .tflint.hcl
plugin "aws" {
  enabled = true
  version = "0.35.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
```

Catches things like a non-existent instance type or deprecated argument before AWS rejects it.

### checkov (what the repo runs, soft-fail today)

```bash
checkov -d . --framework terraform --soft-fail
```

The workflow runs Checkov with `--soft-fail` so findings **don't block** merges yet. Production maturity: remove `--soft-fail`, fix/triage high-severity first, and add a `.checkov.yaml` with documented skips.

### Triage model (misconception #1)

- **"All findings must be fixed or the scan is useless."** No — some findings are intentional (e.g., the ALB controller broad IAM). Correct handling: fix what's real, **document accepted exceptions** (inline `#checkov:skip=CKV_AWS_xx:reason` or config), and fail only on unjustified high-severity items.
- **"validate passing means secure."** `validate` proves syntax/types, not security.

### Common findings and fixes

| Finding | Fix |
|---|---|
| S3 public / no encryption | block public access, SSE (see `labs/01-s3-static-data`, `projects/01-static-site`) |
| SG open `0.0.0.0/0:22` | restrict CIDR (Day 25) |
| IAM `Action:"*"` `Resource:"*"` | scope actions/resources (document exceptions like ALB controller) |
| Missing log retention | set `retention_in_days` |
| No tags | `default_tags` (Day 19) |

## 3. Hands-on build

Run the layers locally:

```bash
terraform fmt -check -recursive
```

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform validate
```

```bash
# if installed:
tflint --init; tflint --recursive
checkov -d . --framework terraform --soft-fail
```

**Predict:** fmt/validate pass (baseline). Checkov emits some findings (soft-fail) — note which are real and which are accepted exceptions.

## 4. Real-time task

**Task:** Triage a scanner report.
1. Run Checkov and pick the top 3 findings.
2. For each: fix it in code **or** add a documented skip with a one-line reason.
3. Re-run to confirm no un-triaged high-severity findings remain.

Acceptance: a written triage table (finding → decision → reason) and a cleaner run.

## 5. Mini-project

Move to enforced scanning for high severity:
- Add `--hard-fail-on HIGH` (or generate a baseline: `--create-baseline`).
- Ensure CI fails on new high-severity issues while allowing the documented baseline.
- Update the workflow accordingly.

Deliverable: updated `.github/workflows/terraform-checks.yml` + `.checkov.yaml`/baseline committed.

## 6. Break-fix lab

**Fault:** a teammate adds an S3 bucket with default (private) settings but Checkov flags `CKV_AWS_19` (no SSE).

**Symptom:** CI Checkov step reports the finding (or fails once hard-fail is on).

**Diagnosis:** read the finding; confirm the bucket lacks `server_side_encryption_configuration`.

**Root cause:** missing encryption config.

**Fix:** add SSE (`aws:kms` or `AES256`) + block-public-access; re-run — green with a real fix, not a skip.

## 7. Plan reasoning

Scanning is pre-plan; it shouldn't change resources, but "fixing" a finding does. Predict the plan impact of a fix (e.g., adding SSE is in-place on the bucket; tightening an SG is in-place). Never silence a finding by loosening infra.

## 8. Production notes

- **Layered gates**: fmt + validate + tflint + security scan + test.
- **Enforce** high severity; **baseline** the rest; document every skip.
- **Accepted exceptions** are legitimate (ALB controller) — record the reason.
- **Secrets scanning** (gitleaks/`git secrets`) alongside IaC scanning.
- **Cost**: tools are free; only AWS applies cost.

## 9. Interview practice (answer aloud)

1. **Q:** Difference between `validate`, `tflint`, and Checkov?
   **A:** validate = syntax/types; tflint = provider-aware lint/best-practice; Checkov = security misconfig scanning.
2. **Q:** How do you handle a legitimate high-severity finding?
   **A:** Document an accepted exception (inline skip/config) with a reason and scope, rather than disabling the whole scan.
3. **Q:** Why run security scans if `validate` passes?
   **A:** validate doesn't assess security posture (public buckets, open SGs, missing encryption).
4. **Q:** How do you roll out enforcement without blocking everyone?
   **A:** Start soft-fail/baseline, fix high severity, then `--hard-fail-on HIGH` so only new issues block.
5. **Q (scenario):** CI now fails on a bucket that's intentionally public for a static site. Approach?
   **A:** Prefer CloudFront OAC (private bucket); if truly public is required, add a scoped, documented skip with justification.

## 10. Exit criteria & self-assessment

- [ ] Ran fmt/validate/tflint/Checkov.
- [ ] Triaged findings (fix vs documented exception).
- [ ] Moved to enforced high-severity scanning.
- [ ] Explained the tool layers.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 42](./day-42-terraform-testing.md) · Next: [Day 44 — Policy as Code](./day-44-policy-as-code.md)
- Reference: [`../.github/workflows/terraform-checks.yml`](../.github/workflows/terraform-checks.yml)
