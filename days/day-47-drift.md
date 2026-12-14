# Day 47 — Drift Detection and Management

| Field | Value |
|---|---|
| **Day** | 47 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 05, 17, 41. |
| **Cost** | Depends on the resource drifted; use a cheap target (tags on a bucket). |
| **Working dir** | `labs/01-s3-static-data` |

## 1. Learning objectives

By the end you can:
1. Detect drift with `terraform plan -detailed-exitcode` and explain exit codes.
2. Distinguish drift from intentional out-of-band changes and choose reconcile vs import vs adopt.
3. Automate drift detection in a scheduled pipeline.
4. Prevent drift with policy, IAM, and process.

## 2. Concept

### What drift is

Drift = the real infrastructure no longer matches Terraform state because someone changed it **outside** Terraform (console, CLI, another tool). `terraform plan` shows it as a diff.

### `-detailed-exitcode`

```bash
terraform plan -detailed-exitcode -out=tfplan
echo "exit: $?"
```

| Exit | Meaning |
|---|---|
| `0` | no changes (no drift) |
| `1` | error |
| `2` | changes present (drift or pending changes) |

This is how you script drift detection in CI.

### Types of "diff" you must tell apart

| Situation | Correct action |
|---|---|
| Someone changed a tag/attribute in console | Reconcile: `apply` to restore (or change code to match intent) |
| Resource was never in state (made by hand) | `terraform import` (Day 05) |
| A resource should be managed now | Import + codify |
| Deliberate manual hotfix | Either codify it or revert; don't leave it drifting |
| Provider/AWS default changed | May require code update; investigate |

### Scheduled drift detection

```yaml
on:
  schedule: [{ cron: "0 6 * * *" }]
jobs:
  drift:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
      - run: terraform init
        working-directory: environments/prod
      - run: |
          terraform plan -detailed-exitcode -out=tfplan
          code=$?
          if [ "$code" -eq 2 ]; then
            echo "::error::Drift detected in prod"; exit 1
          fi
        working-directory: environments/prod
```

### Common misconceptions

- **"`plan` showing changes always means drift."** No — it can be pending config changes too. Compare state vs code vs real separately.
- **"Just `apply` to fix drift."** Blind apply can overwrite legitimate hotfixes or recreate resources; **understand** the diff first.
- **"Drift is harmless."** Unmanaged changes bypass review and can break reproducibility/security.

## 3. Hands-on build

Pick a cheap target (S3 bucket from `labs/01-s3-static-data`), apply, then introduce drift via CLI:

```bash
cd labs/01-s3-static-data
terraform init
terraform apply -auto-approve
# drift: change a tag out-of-band
aws s3api put-bucket-tagging --bucket <bucket> --tagging 'TagSet=[{Key=Drifted,Value=true}]'
terraform plan -detailed-exitcode
echo "exit: $?"    # expect 2
```

**Predict:** plan shows the tag diff; exit code `2`.

## 4. Real-time task

**Task:** Reconcile drift.
1. Confirm exit code 2 and read the diff.
2. Decide: reconcile (`apply`) vs codify (edit `.tf`) vs revert.
3. Apply and re-run `-detailed-exitcode` → exit `0`.

Acceptance: drift detected, then resolved to a clean plan (exit 0).

## 5. Mini-project

Build a drift-check workflow:
- Scheduled daily.
- Uses `-detailed-exitcode`.
- Posts to Slack (or opens an issue) when exit `2`.
- Documents the runbook: read diff → classify → reconcile/import/codify.

Deliverable: workflow + runbook `docs/drift-runbook.md`.

## 6. Break-fix lab

**Fault:** someone deleted a security group rule in the console; `plan` wants to recreate it.

**Symptom:** `plan` shows the rule `+` (recreate).

**Diagnosis:** state still has the rule; real resource lost it → drift.

**Root cause:** out-of-band deletion.

**Fix:** `apply` to restore (this is correct recreate), then investigate who changed it and add guardrails (restrict console write access / SCP).

## 7. Plan reasoning

Predict: out-of-band **tag** change → in-place tag diff. Out-of-band **deletion** of a managed resource → `+` recreate (or replacement). Out-of-band change to an **immutable** attribute → possible `-/+`. Read the symbols before acting. Write the tag-drift prediction and verify.

## 8. Production notes

- **Scheduled drift detection** on critical stacks; alert on exit 2.
- **Restrict out-of-band writes** (IAM/SCP) to reduce drift.
- **Classify before applying** — don't blindly overwrite hotfixes.
- **Import** unmanaged resources; codify intentional changes.
- **Cost**: drift checks are cheap (read-only plan); ignore `-refresh=false` for detection.

## 9. Interview practice (answer aloud)

1. **Q:** How do you detect drift in CI?
   **A:** `terraform plan -detailed-exitcode`; exit 2 means changes → alert/fail the drift job.
2. **Q:** Exit code meanings?
   **A:** 0 no changes, 1 error, 2 changes present.
3. **Q:** Drift vs pending change?
   **A:** Drift is real infra diverged from state; pending change is code diverged from state. `plan` shows both — inspect the resource/source.
4. **Q:** Resource deleted in console — what does plan do?
   **A:** Shows it as `+` to recreate (state still has it) — applying restores it.
5. **Q (scenario):** A teammate hotfixed an SG in prod during an incident. How do you handle the resulting drift?
   **A:** Review the change; if correct, codify it (update `.tf`) and apply so state matches; if not, revert. Never blind-apply.

## 10. Exit criteria & self-assessment

- [ ] Detected drift with `-detailed-exitcode`.
- [ ] Classified and reconciled a diff.
- [ ] Built a scheduled drift check.
- [ ] Explained detection vs blind apply.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 46](./day-46-observability.md) · Next: [Day 48 — Lifecycle and DR](./day-48-lifecycle.md)
