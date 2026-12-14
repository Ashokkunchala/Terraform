# Terraform Risk Playbook — Simple to Heavy (Interview Edition)

Operational task ladder for real Terraform work, ordered by blast radius, with the exact commands, the risk to watch, and the guard for each. Ends with **interview Q&A, answer frames, and scenario drills** so you can speak to every tier confidently.

Risk in Terraform is a function of three things:

1. **The plan symbol** — `+` create, `~` in-place, `-/+` replace (destroy+create), `-` destroy.
2. **Stateful vs stateless** — RDS/S3/DynamoDB vs tags/SGs/env vars.
3. **Blast radius** — one resource → one environment → org-wide.

**Risk appetite rule:** Tier 1 act alone; Tier 2 peer review + plan diff; Tier 3 written change window + backup + two-person.

---

## How to answer ANY risk question in an interview

Use this six-beat frame every time — it signals senior judgment, not memorized commands:

> **Situation** (what changed) → **Plan symbol** (what Terraform wants to do) → **Risk** (data/outage/account) → **Check** (the command I run) → **Safe fix** (the action) → **Prevention** (the guard I add so it can't recur).

One-sentence version: *"I read the plan symbol first, because `-/+` or `-` on a stateful resource is the difference between a change and an incident."*

---

## Risk tiers at a glance

| Tier | Typical tasks | Peak risk | Safe-to-do-alone? |
|---|---|---|---|
| **1 – Simple** | fmt, validate, plan, inspect state, workspace check | stale plan, noisy diffs | Yes |
| **2 – Medium** | apply saved plan, import, `moved`, `-replace`, upgrades | `-/+` destroy, state mismatch | Peer review, non-prod first |
| **3 – Heavy** | state surgery, backend migration, RDS/VPC replacement, multi-account, destroy | data loss, outage, org impact | Change window + backup + two-person |

---

## Tier 1 — Simple (daily, read-only or formatting)

| Task | Command | Risk to watch | Guard |
|---|---|---|---|
| Format | `terraform fmt -recursive` (CI: `terraform fmt -check -recursive`) | noisy diffs hide real change | fmt in pre-commit + CI |
| Validate | `terraform init -backend=false` then `terraform validate` | **syntax/types only** — not behavior, security, or creds | add `tflint`, `checkov`, `terraform test` |
| Preview | `terraform plan -out=tfplan` | plan goes **stale**; contains secrets | treat plan as secret; delete after; re-plan before apply |
| Inspect state | `terraform state list`, `terraform state show ADDR` | read-only, but prints secrets | never paste state/logs publicly |
| Workspace | `terraform workspace show` | applying to the wrong workspace | CI sets `TF_WORKSPACE` + guard |
| Lock file | commit `.terraform.lock.hcl`; `terraform providers lock -platform=linux_amd64 -platform=windows_amd64` | missing platform breaks CI | lock every platform CI uses |
| Graph | `terraform graph` | none (read-only) | use to explain dependencies in interviews |
| Console | `terraform console` | none (read-only) | great for evaluating expressions live |

**Interview soundbite (validate):** *"`validate` proves my configuration is syntactically valid against the provider schema. It does not prove it will deploy, is secure, or that credentials work — that needs plan, security scanning, and a non-prod apply."*

---

## Tier 2 — Medium (single resource, module, or version change)

| Task | Command | Risk to watch | Guard |
|---|---|---|---|
| Apply a saved plan | `terraform apply tfplan` | stale plan; skipped refresh | re-plan on latest `main`, read symbols first |
| In-place change (`~`) | edit + `terraform plan` / `apply` | SG/route change can **cut connectivity** | staged change; know the rollback |
| Import existing | `import {}` block or `terraform import ADDR ID` | config mismatch → **next plan destroys it** | after import, `plan` must be a no-op |
| Rename/refactor | `moved { from = … to = … }` | no `moved` = destroy + create | plan must show `has moved to` |
| Targeted replace | `terraform apply -replace=ADDR` | `-replace` on stateful = data loss; `-target` leaves inconsistent state | stateless only; full plan afterward |
| Upgrade providers | `terraform init -upgrade` in non-prod | new defaults → surprise diffs; removed args | read changelog; `validate` + inspect lock diff |
| Reconcile drift | `terraform plan -refresh-only` → `terraform apply -refresh-only` | adopting drift you didn't intend | classify diff before applying |
| Detect drift | `terraform plan -detailed-exitcode`; check exit code | exit `2` = changes present | 0 none · 1 error · 2 changes |
| Plan as JSON (policy) | `terraform show -json tfplan` | encoding breaks parsers | PowerShell-safe: `cmd /c "terraform show -json tfplan > tfplan.json"` |
| Test | `terraform test` | plan-tests free, apply-tests create real resources | prefer `command = plan`; gate apply-tests |

Exit-code check (PowerShell):
```powershell
terraform plan -detailed-exitcode -out=tfplan
"exit: $LASTEXITCODE"   # 0 none, 1 error, 2 changes
```

**Interview soundbite (moved):** *"Renaming a Terraform address is not renaming the resource. Without a `moved` block Terraform plans destroy+create. I add `moved`, confirm the plan says 'has moved to', then apply — zero recreation."*

---

## Tier 3 — Heavy (irreversible or high blast radius)

| Task | Command | Risk to watch | Guard |
|---|---|---|---|
| State backup | `terraform state pull > backup.tfstate` | none (read) | **always before surgery** |
| State move/remove | `terraform state mv A B`, `terraform state rm A` | corrupt state, orphaned resources, duplicate management | backup, two-person, `plan` after |
| Unlock | `terraform force-unlock ID` | unlocking a **live** run → concurrent writes | confirm holder is dead first |
| Backend migration | new backend + `terraform init -migrate-state` | **split-brain** (two states writing), lost locks | freeze applies, back up both, verify key/version |
| Stateful replacement | RDS/S3/DynamoDB `-/+` or `-` | **data loss / downtime** | snapshots, `prevent_destroy`, `skip_final_snapshot=false`, `force_destroy=false` |
| Network core change | VPC/subnet CIDR edit | cascading `-/+` → RDS subnet group, EKS, ENIs; **outage** | build new VPC, migrate; never change CIDR in place |
| Multi-account/org | `assume_role` provider, SCPs, landing zone | **wrong account**, org-wide deny | caller-identity precondition; plan/apply roles; non-prod first |
| Destroy shared/prod | `terraform destroy` | irreversible; dependency order | `prevent_destroy` on data, snapshot, review the `-` set, maintenance window |
| Big refactor | module/address restructure | dozens of `-/+` | `moved`, import, stage in non-prod, diff plan |

Account-identity guard (catches the worst mistake):
```hcl
data "aws_caller_identity" "current" {}

check "right_account" {
  assert {
    condition     = data.aws_caller_identity.current.account_id == var.expected_account_id
    error_message = "Refusing to run: wrong AWS account."
  }
}
```

**Interview soundbite (backend migration):** *"Moving state is a write to the source of truth. I freeze all applies, back up the current state, run `init -migrate-state`, confirm the new backend key/version, then run a plan that should show zero changes before anyone applies again."*

---

## Plan symbol decoder (memorize)

| Symbol | Meaning | Danger |
|---|---|---|
| `+` | create | low |
| `~` | update in place | low–medium (SG/route) |
| `-/+` | replace: destroy then create | **high on stateful** |
| `+/-` | replace: create then destroy (`create_before_destroy`) | medium |
| `-` | destroy | **high** |
| `<=` | read (data source) | none |

Any `-/+` or `-` on RDS, S3 (with data), DynamoDB, EBS, stateful sets → **STOP and investigate**.

---

## The risk register (the 10 that bite at every tier)

| # | Killer | Guard | Interview one-liner |
|---|---|---|---|
| 1 | `-/+` on a stateful resource | read symbols; snapshots; `prevent_destroy` | "Green apply isn't safe if it replaced a database." |
| 2 | Stale plan / concurrent apply | backend lock + CI `concurrency` + re-plan | "Plan early, apply late, lock always." |
| 3 | Wrong account/region/workspace | `aws_caller_identity` check; `TF_WORKSPACE` guard | "Verify identity, then apply." |
| 4 | State corruption | never hand-edit; `state pull` backup; `state mv/rm/import` | "State is a database; treat writes like surgery." |
| 5 | Secrets in plan/state/logs | Secrets Manager/SSM, `sensitive`, guard `TF_LOG` | "State is a secret store, not a config file." |
| 6 | `for_each` key churn | stable keys + `moved` before renaming | "Keys are identities." |
| 7 | Unpinned refs | `~>` providers, commit lock, modules pinned to tags | "Pinned or it's a lottery." |
| 8 | Destroy wipes data | `force_destroy=false`, final snapshot, `prevent_destroy` | "Destroy is a one-way door." |
| 9 | Broad IAM | scope; document exceptions (ALB controller) | "Least privilege, and name the exceptions." |
| 10 | Cost runaway | budgets/tags, one NAT in dev, destroy labs | "EKS bills the control plane even when idle." |

---

## Guardrails to encode in code

```hcl
# 1) Protect data from accidental destroy; allow external ownership of a field
resource "aws_db_instance" "app" {
  # ...
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [password]
  }
}

# 2) Zero-downtime replacement
resource "aws_acm_certificate" "cert" {
  # ...
  lifecycle { create_before_destroy = true }
}

# 3) Safe rename without recreation
moved {
  from = aws_s3_bucket.old_name
  to   = aws_s3_bucket.logs
}

# 4) Validate inputs at the boundary
variable "environment" {
  type = string
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment must be dev, stage, or prod."
  }
}
```

Provider defaults (tags) + budgets live in the root (see Day 19 and Day 45).

---

## Interview rapid-fire Q&A (say the answer aloud)

**Foundations / state**
1. **Q: What is state, and why is it sensitive?**
   **A:** State maps config addresses to real resource IDs and caches attributes; it can contain secrets, so it must be remote, encrypted, locked, and never committed.
2. **Q: `-detailed-exitcode` codes?**
   **A:** 0 = no changes, 1 = error, 2 = changes present. Scripts use 2 to flag drift/pending changes.
3. **Q: `state pull` / `state push`?**
   **A:** Pull exports state for backup/inspection; push overwrites remote state — only for controlled recovery, never routine edits.
4. **Q: How do you recover corrupt state?**
   **A:** `state pull` current, restore the previous S3 object version (versioning), then plan; never hand-edit JSON.

**Refactors**
5. **Q: `moved` vs `import` vs `state mv`?**
   **A:** `moved` = same resource, new address (no recreate); `import` = adopt an unmanaged resource; `state mv` = manual state-level move (last resort, with backup).
6. **Q: `-replace` vs `taint`?**
   **A:** `-target`-style `-replace=ADDR` is the modern, targeted way to force one resource; `taint` is the legacy state marker. Both must follow a full plan.
7. **Q: A `for_each` key rename destroyed resources — why?**
   **A:** Keys are resource identities; changing keys makes Terraform see new resources. Use stable keys and `moved`.

**Operations**
8. **Q: An apply is stuck on a state lock — steps?**
   **A:** Identify the holder from the lock metadata; confirm it's not a live run; only then `force-unlock ID`. Prevent with CI concurrency.
9. **Q: Why re-plan before apply?**
   **A:** A plan computed earlier can be stale; re-planning on latest state ensures the applied diff matches what was reviewed.
10. **Q: `-target` — when?**
    **A:** Diagnosis/recovery only; it can produce inconsistent state because dependencies are skipped. Follow with a full plan.

**Upgrades / reliability**
11. **Q: Safe provider upgrade?**
    **A:** Changelog, non-prod, bump constraint, `init -upgrade`, `validate`/`plan`, fix removed args, apply non-prod then prod, keep the lock committed.
12. **Q: Drift vs pending change?**
    **A:** Drift = real infra diverged from state; pending change = config diverged from state. `plan` shows both — inspect which side changed.
13. **Q: Two applies racing?**
    **A:** Backend lock rejects the second; add CI `concurrency` with no cancel-in-progress plus remote state + locking.

**AWS / heavy**
14. **Q: Plan shows RDS `-/+`. What do you do?**
    **A:** Stop. Find the forcing attribute, fix the code to avoid replacement, snapshot and schedule a window if truly required, then migrate — never blind-apply.
15. **Q: S3 bucket name changed — migration?**
    **A:** Names are immutable: create the new bucket, sync data, update references, verify, then destroy the old one with approval.
16. **Q: VPC CIDR change?**
    **A:** Build a new VPC and migrate; in-place CIDR change cascades replacement into subnets, RDS subnet groups, and EKS.
17. **Q: Moving state to a new backend?**
    **A:** Freeze applies, back up state, `terraform init -migrate-state`, verify the new key/version, then confirm a zero-change plan.
18. **Q: Applying into another account safely?**
    **A:** Aliased `assume_role` provider + a `check` on `aws_caller_identity` account ID; plan and apply roles scoped by least privilege.
19. **Q: CI is green — is the deploy safe?**
    **A:** No. Green means valid config; safety requires reading the plan symbols, security scanning, and a non-prod apply.

---

## Interview scenario drills (do these, then narrate the frame)

**S1 — RDS forced replace (Tier 3).** Plan shows `-/+ aws_db_instance.app`.
Check: which attribute forces replacement (identifier, subnet group, storage). Risk: data loss/downtime.
Fix: keep the attribute stable or migrate deliberately with a snapshot and window.
Prevent: `prevent_destroy`, `skip_final_snapshot=false`, review `-/+` in PRs.

**S2 — Stuck lock (Tier 3).** Every plan fails `Error acquiring the state lock`.
Check: lock metadata — who/when. Risk: concurrent writes if unlocked live.
Fix: confirm holder is dead → `force-unlock ID`.
Prevent: CI concurrency group + backend locking.

**S3 — Backend migration (Tier 3).** Moving state to a new bucket.
Check: both buckets' object versions/keys. Risk: split-brain.
Fix: freeze, backup, `init -migrate-state`, verify, zero-change plan.
Prevent: document backend change procedure; never two writers.

**S4 — Rename without data loss (Tier 2).** Renamed a resource address.
Check: plan wants `-`/`+`. Risk: deletes real resource.
Fix: add `moved`, confirm plan shows `has moved to`, apply.
Prevent: `moved` blocks in every refactor; `prevent_destroy` on data.

**S5 — Wrong account (Tier 3).** Applying with stale credentials.
Check: `aws sts get-caller-identity`. Risk: writes into the wrong account.
Fix: stop, re-auth, apply to the correct account.
Prevent: `check` precondition on account ID; per-env roles.

**S6 — VPC CIDR edit (Tier 3).** PR changes the VPC CIDR.
Check: plan shows replacement of VPC/subnets. Risk: outage across all dependent services.
Fix: new VPC + migration. Prevent: CIDR immutable by policy/review.

---

## 60-second answer templates

- **"How do you keep Terraform safe?"** → *"Remote state with locking and encryption, pinned providers/modules, plan review focusing on `-/+` and `-`, CI with OIDC and approvals, and `prevent_destroy`/snapshots on data."*
- **"How do you handle a scary plan?"** → *"Read the symbols, identify stateful `-/+` or `-`, check the forcing attribute, snapshot, and either refactor to avoid replacement or schedule a window — never blind-apply."*
- **"How do you recover from a failed run?"** → *"Back up state, identify whether it's a lock, partial apply, or corruption, restore from the versioned backend if needed, then plan to zero before continuing."*
- **"How do you prove it's better?"** → *"A zero-change plan (`-detailed-exitcode` = 0), passing tests/scanning, a non-prod apply, and a cost delta."*

---

## Verify after any Tier 2/3 change

```powershell
terraform plan -detailed-exitcode; "exit: $LASTEXITCODE"   # expect 0
terraform output                                            # sanity
aws sts get-caller-identity                                 # confirm account/role
# cost: infracost diff or budget check
```

---

## Related

- Hands-on lessons: [Day 18 (state ops)](../days/day-18-state-operations.md), [Day 23 (moved)](../days/day-23-moved-blocks.md), [Day 24 (import)](../days/day-24-import.md), [Day 47 (drift)](../days/day-47-drift.md), [Day 48 (lifecycle/DR)](../days/day-48-lifecycle.md), [Day 56 (troubleshooting)](../days/day-56-troubleshooting.md), [Day 57 (review)](../days/day-57-production-code-review.md).
- Scenario banks: [Real-time interview scenarios](./REAL_TIME_INTERVIEW_SCENARIOS.md), [Real-world scenarios](./REAL_WORLD_SCENARIOS.md), [Interview Q&A bank](./INTERVIEW_QUESTIONS_PERFECT_ANSWERS.md).
- Curriculum index: [60-day lessons](../days/README.md).
