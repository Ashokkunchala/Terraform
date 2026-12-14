# Day 50 — Terraform and Provider Upgrades

| Field | Value |
|---|---|
| **Day** | 50 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 16–20, 41. |
| **Cost** | Upgrade practice is free; apply only on cheap/local resources. |
| **Working dir** | repo root |

## 1. Learning objectives

By the end you can:
1. Plan and execute a Terraform core upgrade and an AWS provider major upgrade.
2. Read `terraform init`/`plan` deprecation signals and the provider changelog.
3. Avoid the classic upgrade failures (state schema changes, removed arguments).
4. Use `terraform providers`, `-upgrade`, and version constraints correctly.

## 2. Concept

### Upgrade sequence (safe)

```
1. Read CHANGELOG (provider + terraform) for breaking changes
2. Branch; update required_version / provider version constraint
3. terraform init -upgrade
4. terraform validate
5. terraform plan   (expect deprecation warnings, schema moves)
6. Resolve in code (rename/replace removed args)
7. Apply on non-prod → verify → prod
```

```bash
terraform version
terraform providers
terraform init -upgrade
terraform validate
terraform plan
```

### Constraints and lock file (misconception #1)

- `~> 5.0` allows `5.x` but not `6.0`; `>= 5.0` is risky and non-reproducible.
- `.terraform.lock.hcl` pins exact provider versions/hashes — **commit it**.
- `init -upgrade` updates the lock within the allowed constraints.
- Removing the lock or loosening constraints ("just make it work") causes drift across machines/CI.

### Common upgrade breakages

| Symptom | Cause | Fix |
|---|---|---|
| "Unsupported argument" | provider removed/renamed attr | follow changelog, edit code |
| state schema error | core/provider state migration | run `init`; check migration notes; backup state first |
| new `plan` diff (default changed) | provider default behavior changed | set the attribute explicitly to intended value |
| deprecation warnings | deprecated arg | replace with the recommended arg now |

### `moved` blocks (misconception #2)

If an upgrade/refactor renames a resource address, `moved { from = ... to = ... }` prevents destroy/recreate. It's not upgrade-specific but essential when code changes addresses.

```hcl
moved {
  from = aws_instance.web
  to   = aws_instance.app
}
```

### Deprecation ≠ removal

Deprecation warnings are early signals; act on them before they become hard errors in a future major version. Don't ignore them.

## 3. Hands-on build

Inspect and (carefully) upgrade providers in a low-risk root:

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform providers
terraform version
```

**Predict:** current pinned versions shown; no AWS cost. Read `versions.tf` constraints.

## 4. Real-time task

**Task:** Simulate a minor upgrade.
1. `terraform init -upgrade` in a small root with a `~>` constraint.
2. Diff `.terraform.lock.hcl` to see the version change.
3. `terraform validate` + `terraform plan` → confirm no unexpected diffs.
4. Document the changed version.

Acceptance: lock file updated within constraint; validate/plan clean.

## 5. Mini-project

Upgrade runbook (`docs/upgrades.md`) covering:
- Pre-checks (changelog, backup state, non-prod first).
- Commands (`init -upgrade`, `validate`, `plan`).
- Rollback (revert constraint + `init`, or restore state snapshot).
- Handling schema migrations + `moved` blocks.

Deliverable: runbook + a completed practice upgrade with notes.

## 6. Break-fix lab

**Fault:** after a provider major bump, `plan` errors "Unsupported argument: `aws_s3_bucket.acl`" (argument removed).

**Symptom:** hard error on a removed attribute.

**Diagnosis:** changelog + error message; ACL moved to a separate `aws_s3_bucket_acl` resource.

**Root cause:** provider removed inline attrs in the major version.

**Fix:** replace with the standalone resource (`aws_s3_bucket_acl` / `aws_s3_bucket_ownership_controls`), re-plan; watch for state moves (`moved`/`import`).

## 7. Plan reasoning

Predict: bumping provider within `~>` updates the lock, usually no infra change. A major bump may show attribute-default diffs or require code edits (then a real plan diff). Changing `required_version` doesn't change infra but gates CI's Terraform version. Write predictions.

## 8. Production notes

- **Pin + commit lock file**; use `~>` constraints.
- **Changelog review** + non-prod first + state backup before major upgrades.
- **Act on deprecations** early.
- **`moved` blocks** for address changes during refactors/upgrades.
- **Cost**: upgrades are free; careless applies aren't.

## 9. Interview practice (answer aloud)

1. **Q:** Safe Terraform/provider upgrade process?
   **A:** Review changelogs, branch, update constraints, `init -upgrade`, validate, plan, fix code, apply non-prod then prod, with state backup.
2. **Q:** `~> 5.0` vs `>= 5.0`?
   **A:** `~>` allows patch/minor within major (reproducible); `>=` allows breaking majors (risky).
3. **Q:** Role of `.terraform.lock.hcl`?
   **A:** Pins exact provider versions/hashes for reproducibility; commit it.
4. **Q:** Provider removed an argument — what do you do?
   **A:** Follow the changelog to the replacement resource/arg; edit code; handle state moves/imports as needed.
5. **Q (scenario):** Upgrade causes unexpected `plan` diffs in prod. Approach?
   **A:** Investigate changed defaults/schema in the changelog; set attributes explicitly to intended values; validate on non-prod; consider delaying if rippling.

## 10. Exit criteria & self-assessment

- [ ] Explained the upgrade sequence.
- [ ] Updated lock via `init -upgrade`.
- [ ] Handled a removed-argument scenario.
- [ ] Wrote an upgrade runbook.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 49](./day-49-workspaces-and-state-boundaries.md) · Next: [Day 51 — Provider Aliases](./day-51-provider-aliases.md)
