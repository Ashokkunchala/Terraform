# Day 44 — Policy as Code

| Field | Value |
|---|---|
| **Day** | 44 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 41–43; CI. |
| **Cost** | Open Policy Agent / Conftest / Sentinel — free (Sentinel requires Terraform Enterprise/Cloud). |
| **Working dir** | `policy/` (create) |

## 1. Learning objectives

By the end you can:
1. Write an OPA/Rego policy that enforces a guardrail (e.g., required tags, no public S3, allowed regions).
2. Evaluate it against a Terraform plan with Conftest in CI.
3. Explain policy-as-code vs security scanning (they overlap but differ in intent).
4. Discuss Sentinel (Terraform Enterprise) vs OSS OPA/Conftest.

## 2. Concept

### Policy vs scan

| | Security scan (Checkov/Trivy) | Policy as code (OPA) |
|---|---|---|
| Nature | opinionated rule set | **your** org guardrails |
| Input | config/plan | config/plan JSON |
| Output | findings | allow/deny decisions you control |
| Enforce | baseline/severity | explicit pass/fail gates |

Policy encodes **org-specific** rules: "every resource must have `Owner` and `Environment` tags", "only `us-east-1`/`us-west-2`", "no public S3".

### Rego example — required tags

```rego
package terraform

required_tags := {"Project", "Environment", "Owner", "ManagedBy"}

deny[msg] {
  rc := input.resource_changes[_]
  rc.type == "aws_s3_bucket"
  rc.change.after.tags == null
  msg := sprintf("%s is missing required tags", [rc.address])
}

deny[msg] {
  rc := input.resource_changes[_]
  rc.change.after.tags
  missing := required_tags - {k | rc.change.after.tags[k]}
  count(missing) > 0
  msg := sprintf("%s missing tags: %v", [rc.address, missing])
}

deny[msg] {
  rc := input.resource_changes[_]
  rc.type == "aws_s3_bucket_public_access_block"
  rc.change.after.block_public_acls == false
  msg := sprintf("%s must block public ACLs", [rc.address])
}

deny[msg] {
  rc := input.resource_changes[_]
  rc.change.after.region
  not startswith(rc.change.after.region, "us-")
  msg := sprintf("%s uses disallowed region %s", [rc.address, rc.change.after.region])
}
```

### Evaluate with Conftest against a plan

```bash
terraform plan -out=tfplan.binary >/dev/null
terraform show -json tfplan.binary > tfplan.json
conftest test tfplan.json --policy policy/
```

Non-zero exit = policy violation → CI fails.

### Common misconceptions

- **"OPA replaces Checkov."** They complement: Checkov covers broad AWS best practices; OPA encodes org-specific rules Checkov can't know.
- **"Policies run on HCL source."** Best practice is evaluate the **plan JSON** (what will actually change), not raw `.tf`.
- **"Deny-everything is good policy."** Over-strict policies cause bypasses; scope to real risks and give clear messages.

## 3. Hands-on build

Create `policy/required_tags.rego` (above) and a bad fixture:

```bash
terraform plan -out=tfplan.binary >/dev/null
terraform show -json tfplan.binary > tfplan.json
conftest test tfplan.json --policy policy/
```

**Predict:** the bucket without tags triggers a deny with a clear message; exit code non-zero.

## 4. Real-time task

**Task:** Enforce and satisfy a guardrail.
1. Run Conftest → see the deny.
2. Add proper tags/default_tags to the resource.
3. Re-plan, re-evaluate → pass.

Acceptance: deny before, pass after — proving the policy is wired to the plan, not just the source.

## 5. Mini-project

Add three guardrails and wire to CI:
- Required tags (above).
- No `0.0.0.0/0` ingress on port 22/3389.
- Disallowed regions.
Add a CI step: `terraform show -json` → `conftest test` in the plan job.

Deliverable: `policy/*.rego` + CI step + notes on each rule.

## 6. Break-fix lab

**Fault:** a policy denies a resource that legitimately has tags, because tags come from provider `default_tags` and aren't visible on the resource block.

**Symptom:** false-positive deny.

**Diagnosis:** inspect `tfplan.json` — `default_tags` may not appear on each resource's `after` in all provider versions/plan encodings.

**Root cause:** policy evaluated per-resource `tags` without accounting for default_tags representation.

**Fix:** evaluate the **plan's** effective tags (or assert at the provider/module boundary), and keep default_tags in code so the plan reflects merged tags. Document the nuance.

## 7. Plan reasoning

Policy evaluation is post-plan. Predict: adding `default_tags` changes the plan's effective tags → policy pass. Tightening a policy doesn't change infra but can block a plan — communicate before rollout to avoid surprise CI failures.

## 8. Production notes

- **Evaluate plan JSON**, not source.
- **Clear deny messages** so engineers can self-fix.
- **Scope guardrails** to real risk; review policies like code (versioned, tested).
- **Complement** scanning; don't duplicate.
- **Sentinel** if on Terraform Cloud/Enterprise; **OPA/Conftest** for OSS CI.

## 9. Interview practice (answer aloud)

1. **Q:** Policy-as-code vs security scanning?
   **A:** Scanning applies opinionated best-practice rules; policy encodes your org's guardrails and returns explicit allow/deny.
2. **Q:** What input should policies evaluate?
   **A:** The Terraform **plan JSON** (`terraform show -json`), so decisions reflect actual intended changes.
3. **Q:** How do you wire OPA into CI?
   **A:** Plan → JSON → `conftest test ... --policy`; non-zero exit fails the job.
4. **Q:** Sentinel vs OPA?
   **A:** Sentinel is HashiCorp's policy framework tied to Terraform Cloud/Enterprise; OPA/Conftest is open-source and CI-agnostic.
5. **Q (scenario):** A guardrail denies all changes because tags come from `default_tags`. Fix?
   **A:** Evaluate effective/merged tags from the plan (or at the provider/module boundary), not per-resource raw `tags`; keep the guardrail but fix the evaluation.

## 10. Exit criteria & self-assessment

- [ ] Wrote a Rego guardrail.
- [ ] Evaluated it against a plan with Conftest.
- [ ] Demonstrated deny-before/pass-after.
- [ ] Wired policies into CI.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 43](./day-43-linting-and-security.md) · Next: [Day 45 — Cost Engineering](./day-45-cost-engineering.md)
