# Day 24 — Import

| Field | Value |
|---|---|
| **Day** | 24 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Days 16–23. |
| **Cost** | None to practice locally; importing real AWS resources is read + state write (no new cost, but touches real objects). |
| **Working dir** | `labs/01-s3-static-data` (read-only plan) / scratch |

## 1. Learning objectives

By the end you can:
1. Adopt existing infrastructure with the declarative `import` block (Terraform ≥ 1.5).
2. Use the legacy `terraform import` CLI and explain why the block is preferred.
3. Reconcile configuration after import until `plan` is clean.
4. Import an existing resource that was created manually or by another tool.

## 2. Concept

### Two ways to import

| Method | Declarative | Reviewable | Terraform version |
|---|---|---|---|
| `import { to = ...; id = ... }` block | yes | yes (in PR/plan) | ≥ 1.5 |
| `terraform import ADDR ID` CLI | no | no | all |

**Prefer the block** — it's in code, shows in the plan (`-`/plan import), and is reproducible.

### Declarative import

```hcl
import {
  to = aws_s3_bucket.site
  id = "my-existing-bucket"
}

resource "aws_s3_bucket" "site" {
  bucket = "my-existing-bucket"
  # ... must match reality closely
}
```

Run `terraform plan` — it proposes to import the object (symbol `→` / "will be imported"), then reconcile differences (tags, versioning, policies) until the plan shows no changes.

### Legacy CLI import

```bash
terraform import aws_s3_bucket.site my-existing-bucket
# Then: write matching config and run plan; reconcile until clean.
```

The CLI import updates state immediately (not reviewable in a PR). The next `plan` will usually show changes because the config isn't yet aligned.

### Why reconcile matters (misconception #1)

Import only adds the object to **state**. It does **not** generate config or rewrite the real object. After import, Terraform compares the **existing real attributes** against your **config** and plans to change the real object to match your config. If your config omits settings the resource has (or differs), you'll see updates — or worse, replacements (e.g., changing an immutable field). Always reconcile before trusting the plan.

### Generating config (helpers)

For complex resources, generate config from an existing object:

```bash
terraform plan -generate-config-out=generated.tf
```

(with an `import` block; Terraform writes a `generated.tf` skeleton). Review it — generated config may not match your conventions/tags.

### Import into modules and for_each

```hcl
import {
  to = module.app.terraform_data.instance
  id = "existing-id"
}
```

For `for_each`, target keyed addresses: `to = aws_instance.web["a"]`.

### Common misconceptions

- **"Import downloads the config."** No — you write/align config; import only records state (helpers can generate a draft).
- **"Import is safe on anything."** Importing a **replacement-prone** resource with mismatched config can plan a destroy/replace — inspect the plan.
- **"CLI import is equivalent to the block."** The block is reviewable in plan/PR; CLI is imperative.

## 3. Hands-on build

Practice the loop with a cloud-free analogue, then read the real AWS example.

**Cloud-free** (`practicals/24-import/`): any `terraform_data` can be imported by its stored `id`:

```bash
cd practicals/24-import
terraform apply -auto-approve
ID=$(terraform output -raw id)              # PowerShell: $ID = terraform output -raw id
terraform state rm terraform_data.x         # forget it
# write config declaring terraform_data.x and an import block targeting $ID
terraform plan                              # shows import
terraform apply
terraform plan                              # clean
```

**AWS read path** — inspect `labs/01-s3-static-data` and write an `import` block for a bucket you already own (do **not** apply changes; review the plan). Use `terraform plan -generate-config-out=gen.tf` to draft config.

**Predict:** after forgetting then importing with matching config, `plan` is clean. With mismatched config (e.g., missing `versioning`), plan shows updates to realign.

## 4. Real-time task

**Task:** Adopt a manually-created bucket.
1. Create a bucket in the console (sandbox) with versioning OFF.
2. Write config for it (bucket name only) + an `import` block.
3. `plan` → import, then likely no diff (if config matches) or a diff for `versioning`/tags.
4. Decide: align config to current reality (no change to bucket) **or** intentionally enable versioning (a real change), review, apply.
5. Confirm `state list` shows the imported address.

Acceptance: clean plan after reconciliation; you can explain which differences you accepted vs changed.

## 5. Mini-project

`docs/import-runbook.md` (in your notes) + working example:
- Document the block-based import flow for one resource type.
- Include `-generate-config-out` and a reconciliation checklist (tags, encryption, versioning, policies, lifecycle).
- Warn about replacement-prone attributes.
- Include cleanup (don't destroy imported production objects in a learning session).

## 6. Break/fix lab

**Fault:** import a resource whose config **omits** a setting the real object has (e.g., config has no `versioning`, but the bucket has versioning enabled).

**Symptom:** after import, `plan` shows an in-place update that would **disable** versioning (Terraform wants reality to match config).

**Diagnosis:** read the plan; identify attributes not represented in config.

**Root cause:** config must describe the desired state; unmanaged attributes are planned back to defaults.

**Fix:** add the matching configuration (or intentionally change it). Re-plan until no unintended changes remain.

## 7. Plan reasoning

Predict:
- Import with matching config → import action only, then clean.
- Import with missing optional settings → in-place `~` to remove them.
- Import with a mismatched immutable field → possible `-/+` (dangerous) — align config or plan a migration.
Write these, then verify the first two on a test object.

## 8. Production notes

- **Import is read + state write** — no new resources, but it touches real objects; review the plan for destructive realignments.
- **Never import into production without a clean plan** showing only intended changes.
- **Use `-generate-config-out`** for complex types, then human-review and add org tags/standards.
- **Guard with `prevent_destroy`** on critical imported resources to block accidental replacement.
- **Document provenance** (who created it, why managed now) in the PR.

## 9. Interview practice (answer aloud)

1. **Q:** Does `import` generate configuration?
   **A:** No (the block doesn't; `plan -generate-config-out` can draft a skeleton). You write/align config, then reconcile.
2. **Q:** Why prefer the `import` block over the CLI?
   **A:** It's declarative, code-reviewed, shown in the plan, and reproducible across environments.
3. **Q:** After import, plan shows changes. Why?
   **A:** Config differs from the real object; Terraform plans to make reality match config. Reconcile config or accept intended changes.
4. **Q:** How do you import into a module or for_each address?
   **A:** Target the full address: `to = module.x.resource.y` or `to = resource.y["key"]`.
5. **Q (scenario):** Importing a production DB shows `-/+`. What do you do?
   **A:** Stop. Align config to current reality (no replacement), or plan a deliberate migration with backups and approval — never apply a forced replacement of a database.

## 10. Exit criteria & self-assessment

- [ ] Imported a resource with a block and confirmed state.
- [ ] Used `-generate-config-out` (or documented it).
- [ ] Reconciled config to a clean plan.
- [ ] Explained import vs generate-config.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 23](./day-23-moved-blocks.md) · Next: [Day 25 — VPC Architecture](./day-25-vpc-architecture.md)
- Lab: [`../labs/01-s3-static-data/`](../labs/01-s3-static-data/)
