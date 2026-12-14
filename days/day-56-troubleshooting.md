# Day 56 — Troubleshooting and Performance

| Field | Value |
|---|---|
| **Day** | 56 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 17, 41, 47, 50. |
| **Cost** | Diagnosis is mostly free; applies depend on target. |
| **Working dir** | repo root |

## 1. Learning objectives

By the end you can:
1. Read and act on the most common Terraform errors (state lock, cycles, provider auth, `for_each` unknown).
2. Use `TF_LOG`, `terraform graph`, and `-target` responsibly for diagnosis.
3. Speed up large plans (refresh control, parallelism, state scope).
4. Recover corrupt/locked state safely.

## 2. Concept

### Error → cause → fix table

| Error | Cause | Fix |
|---|---|---|
| `Error acquiring the state lock` | concurrent run / stale lock | wait; find holder; only `force-unlock` if truly dead |
| `Cycle: module.a, module.b` | circular references | invert dependency (Day 55) |
| `Invalid for_each argument ... depends on resource attributes` | unknown values at plan | compute keys from known/static values; restructure |
| `Error: configuring ... provider ... NoCredentialProviders` | creds/profile/region missing | `aws sts get-caller-identity`; set provider/env |
| `Provider produced inconsistent result` | provider bug/drift | upgrade provider; inspect state |
| `Resource already exists` | unmanaged resource | `terraform import` (Day 05) |
| Plan hangs/times out | huge state/refresh/network | scope state, `-parallelism`, targeted refresh |

### Diagnostics toolkit

```bash
# Verbose provider/backend logs (writes sensitive info—guard them)
$env:TF_LOG="DEBUG"; terraform plan

# Dependency graph (dot → png)
terraform graph | Out-File -Encoding ascii graph.dot

# Show current state / specific address
terraform state list
terraform state show aws_instance.web

# Targeted operation (diagnosis only, not for normal flow)
terraform plan -target=module.app
```

**`-target` caution (misconception #1):** it's a debugging tool, not a deployment strategy. Targeted applies can produce inconsistent state (skipping dependencies). Use rarely and follow with a full plan.

### Performance (misconception #2)

- **Big monolith state** → slow plans. Fix: **split state** by lifecycle (Day 49), not by tweaking flags.
- **`-parallelism=N`** (default 10) can speed or overload APIs; change deliberately.
- **`-refresh=false`** speeds plans but **hides drift** — only for quick iteration, never for drift detection.
- **`-target`** doesn't speed up legitimate workflows; it hides dependencies.

### State recovery

```bash
# Backup state before surgery
terraform state pull > backup.tfstate

# If a lock is truly stale (holder is dead, confirmed):
terraform force-unlock <LOCK_ID>

# Corrupt state: restore from S3 versioning (previous object version)
aws s3api list-object-versions --bucket <bucket> --prefix <key>
aws s3api copy-object --bucket <bucket> --key <key> --copy-source "<bucket>/<key>?versionId=<vid>"
```

Never hand-edit state JSON. Use `state mv/rm/import`.

## 3. Hands-on build

Practice safe diagnostics in `labs/00-local-basics`:

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform state list
terraform graph | Out-File -Encoding ascii graph.dot
```

**Predict:** graph shows provider/resource nodes; `state list` shows current (local) resources.

## 4. Real-time task

**Task:** Reproduce and resolve a `for_each` error.
1. Try `for_each = { for s in aws_subnet.x : s.id => s }` (unknown keys at plan).
2. Observe the "Invalid for_each argument" error.
3. Restructure to key by a known value (`for i, s in ... : i => s` or static names) and re-plan.

Acceptance: error reproduced, then plan succeeds with known keys.

## 5. Mini-project

Write `docs/troubleshooting.md`:
- Top 10 errors → cause → fix (expand the table above).
- Lock recovery procedure with the "confirm holder is dead" rule.
- When (not) to use `-target`, `-refresh=false`.
- State backup/restore from S3 versioning.

Deliverable: tested runbook referencing real commands.

## 6. Break-fix lab

**Fault:** a CI run errored and left a **stale** lock in DynamoDB/S3.

**Symptom:** every subsequent plan fails with `Error acquiring the state lock`.

**Diagnosis:** the lock info shows a run/role/session; confirm that run is truly finished (not still running).

**Root cause:** crashed/harshly-terminated run left the lock.

**Fix:** confirm the holder is dead → `terraform force-unlock <ID>`; add CI concurrency/lock hygiene so it doesn't recur (Day 41). Never force-unlock a live run.

## 7. Plan reasoning

Predict the plan effect of each diagnostic flag: `-refresh=false` skips reads (faster, hides drift); `-target` limits to a subtree (risks inconsistency); `-parallelism` only changes timing, not result. Write predictions, then verify the `-target` inconsistency risk on a small stack.

## 8. Production notes

- **State hygiene**: split big states; version the bucket; never hand-edit.
- **Lock discipline**: CI concurrency + confirm-before-force-unlock.
- **Logging**: `TF_LOG` temporarily, redact secrets.
- **Performance**: address root cause (state size/scope), not flags.
- **Runbooks** for lock/state recovery.

## 9. Interview practice (answer aloud)

1. **Q:** `Error acquiring the state lock` — steps?
   **A:** Find the holder, confirm it's dead, then `force-unlock <id>`; otherwise wait. Prevent via CI concurrency.
2. **Q:** Why can `for_each` fail with unknown keys?
   **A:** Keys must be known at plan; derive them from static/known values, not computed resource attributes.
3. **Q:** When is `-target` acceptable?
   **A:** Diagnosis/recovery only; it can create state inconsistencies—follow with a full plan.
4. **Q:** How do you speed up slow plans?
   **A:** Split large state by lifecycle, scope changes, sane `-parallelism`; avoid `-refresh=false` except for quick iteration.
5. **Q (scenario):** State looks corrupt after a failed run. Recovery?
   **A:** Back up current state, restore the previous S3 object version (versioning), then `plan`; avoid manual JSON edits.

## 10. Exit criteria & self-assessment

- [ ] Diagnosed common errors.
- [ ] Used `state`/`graph`/`TF_LOG` safely.
- [ ] Resolved a lock/for_each issue.
- [ ] Wrote a troubleshooting runbook.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 55](./day-55-module-composition.md) · Next: [Day 57 — Production Code Review](./day-57-production-code-review.md)
