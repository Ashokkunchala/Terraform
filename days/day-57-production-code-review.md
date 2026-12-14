# Day 57 — Production Code Review

| Field | Value |
|---|---|
| **Day** | 57 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 41–56 (all prior). |
| **Cost** | Review only. |
| **Working dir** | repo root |

## 1. Learning objectives

By the end you can:
1. Apply a consistent checklist to review Terraform PRs.
2. Spot high-risk patterns (destroy, locks, broad IAM, public exposure, no versions).
3. Give actionable review comments (risk → fix), not style nitpicks.
4. Balance correctness, security, cost, and operability in review.

## 2. Concept

### The review checklist

**Correctness**
- [ ] `fmt`/`validate`/`test` pass; plan reviewed (not just `apply`).
- [ ] Resource addresses stable; `moved` blocks where renamed.
- [ ] Dependencies explicit; no cycles.

**State & lifecycle**
- [ ] No accidental `-/+` on stateful resources; `prevent_destroy` on critical data.
- [ ] `create_before_destroy` where downtime matters.
- [ ] `ignore_changes` only where an external system owns the field.

**Security**
- [ ] Least-privilege IAM (no `*:*`); broad exceptions documented.
- [ ] No public S3/SG `0.0.0.0/0` on admin ports; encryption on.
- [ ] Secrets not in code/state plaintext; log retention set.

**Versions & reproducibility**
- [ ] Providers pinned (`~>`), lock file committed, `required_version` set.
- [ ] Modules pinned to tags, not branches.

**Cost & operations**
- [ ] Multi-AZ/NAT/instance sizes appropriate to env; budgets/tags.
- [ ] Alarms/logs for new services; tags via `default_tags`.

**Code quality**
- [ ] Variables typed + described + validated; outputs exported.
- [ ] No hardcoded account IDs/regions; DRY modules.

### High-risk patterns to flag immediately (misconception)

- **"Looks fine, plan is green."** A green plan can still destroy a database (`-/+`) or open `0.0.0.0/0:22`. **Read the plan symbols**, not just success.
- **Broad IAM** in new code without a documented reason.
- **`count`/`for_each` key changes** that shift resource addresses (causing churn).

### Giving good comments (misconception #2)

Bad: "use modules." Good: "**Risk:** this SG allows `0.0.0.0/0` on 22 (internet SSH). **Fix:** restrict to the bastion CIDR (see `modules/vpc` SG pattern)." Tie every comment to a concrete risk and a suggested change.

## 3. Hands-on build

Review the repo's own sensitive spots deliberately:
- `projects/03-eks-platform/iam.tf` — ALB controller broad policy (documented exception?).
- `projects/02-ecs-platform/*` — SG rules, RDS settings, env vars.
- Any `count`/`for_each` on stateful resources.

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** note any `-/+` on RDS/critical resources and any broad SG/IAM before commenting.

## 4. Real-time task

**Task:** Review a real PR/diff.
1. Read `git diff` for one change.
2. Run plan; inspect symbols for destroy/replace.
3. Produce 3–5 comments in **Risk → Fix** format.
4. Classify each finding: must-fix / should-fix / nit.

Acceptance: at least one substantive risk caught via the plan (not just the diff).

## 5. Mini-project

Create `docs/review-checklist.md` (from above) and apply it to open PRs or the repo's own modules; record findings and resolutions.

Deliverable: checklist + a reviewed change with evidence.

## 6. Break-fix lab

**Fault:** a PR "refactors" an ECS service by changing the task definition's container name, causing a rolling replace; the plan shows the service `-/+` unexpectedly? (Actually service updates in place.) Better fault: a refactor changes a `for_each` map from `{ web = ... }` to `{ app = ... }`, so all instances are destroyed/recreated.

**Symptom:** plan shows `-/+` (destroy) of resources during a "cleanup."

**Diagnosis:** read the plan; resource keys changed → Terraform sees new resources.

**Root cause:** `for_each` key rename without `moved`.

**Fix:** add `moved` blocks (or revert keys) to preserve resources; re-plan to confirm no destroy.

## 7. Plan reasoning

The reviewer's job is to **predict the apply** from the plan: `+` create, `~` in-place, `-/+` replace (danger), `-` destroy (danger). Flag every `-`/`-/+` on stateful resources. Write the predicted impact for the PR you review.

## 8. Production notes

- **Review the plan, not just the code.** Symbols are the truth of the apply.
- **Flag destroys/replacements** on data/compute as high risk.
- **Least-privilege + no public exposure + encryption** every time.
- **Pinned versions + lock file** for reproducibility.
- **Actionable comments** (risk → fix), scaled to change size.

## 9. Interview practice (answer aloud)

1. **Q:** What do you check first in a Terraform PR?
   **A:** The plan symbols for destroy/replace on critical resources, then security (IAM/SG/public), then versions/state.
2. **Q:** A green plan—why keep reviewing?
   **A:** Green means no error, not safe; it can still `-/+` a database or open an insecure SG.
3. **Q:** How do you catch accidental resource replacement?
   **A:** Inspect `-/+` in the plan; ensure keys/addresses are stable and use `moved` blocks.
4. **Q:** How do you comment on broad IAM?
   **A:** State the risk, request least-privilege scoping, and require a documented exception if truly necessary.
5. **Q (scenario):** PR "cleans up" `for_each` keys and the plan shows many `-/+`. Comment?
   **A:** Must-fix: renaming keys destroys/recreates; add `moved` blocks or keep keys stable, then re-plan to prove no destroy.

## 10. Exit criteria & self-assessment

- [ ] Applied the checklist to a real change.
- [ ] Caught a risk from the plan, not just the diff.
- [ ] Gave risk→fix comments.
- [ ] Used `moved` to prevent replacement.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 56](./day-56-troubleshooting.md) · Next: [Day 58 — Capstone 1](./day-58-capstone-1.md)
