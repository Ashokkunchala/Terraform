# Day 16 — State Fundamentals

| Field | Value |
|---|---|
| **Day** | 16 / 60 |
| **Level** | L2 — State, lifecycle & modules |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–15. |
| **Cost** | None (local state in a cloud-free lab). |
| **Working dir** | `labs/00-local-basics` |

## 1. Learning objectives

By the end you can:
1. Explain what Terraform state contains and why it exists.
2. Read state safely (`state list`, `state show`, `show -json`) and explain addresses and attributes.
3. Explain why state is sensitive and must never be committed.
4. Describe state formats (JSON), lineage, serial, and the meaning of a "refreshed" state.

## 2. Concept

### What state is

State is Terraform's record of **what it manages** and **the attributes last observed**:

```json
{
  "version": 4,
  "terraform_version": "1.9.8",
  "serial": 3,
  "lineage": "…uuid…",
  "outputs": { … },
  "resources": [
    {
      "mode": "managed",
      "type": "terraform_data",
      "name": "app",
      "provider": "provider[\"terraform.io/builtin/terraform\"]",
      "instances": [ { "schema_version": 0, "attributes": { "id": "…", "input": "demo" } } ]
    }
  ]
}
```

Key fields:
- `serial` increments on every state write (used for optimistic locking).
- `lineage` identifies the state across copies (detects accidental mixing).
- `resources[].instances[].attributes` = cached values (so plan doesn't need a full API read for everything).

### Why state exists

1. **Mapping** — config address (`aws_s3_bucket.site`) → real object ID (bucket name).
2. **Metadata** — dependencies, provider info, schema versions.
3. **Performance** — cached attributes reduce API calls.

### Where state lives

- **Local** by default: `terraform.tfstate` (and `terraform.tfstate.backup`).
- **Remote** (teams): S3/AzureRM/GCS/Consul/HCP — configured via a `backend` block (Day 17).

### Safe inspection

```bash
terraform state list                 # addresses only
terraform state show terraform_data.app   # one resource's attributes
terraform show -json | Out-File state.json  # full JSON (redact before sharing)
terraform show                       # human-readable current state
```

Never hand-edit `terraform.tfstate`. Never commit it. `.gitignore` already excludes `*.tfstate` and `*.tfstate.*`.

### Refreshed state (misconception #1)

State is **not** live truth. By default `plan`/`apply` **refresh** first: it queries the provider for current values and updates state *in memory* (and writes on apply). If drift exists, the refresh surfaces it. `-refresh=false` skips this and can make a plan wrong.

### Sensitive data in state (misconception #2)

State can contain plaintext secrets (passwords, keys) even when outputs are `sensitive`. Treat state as a secret: encrypt, restrict access, never paste it in tickets.

### State locking (why it matters)

Without locking, two concurrent applies can corrupt state. Remote backends provide locking (S3 native lockfile or DynamoDB; AzureRM/GCS native). Local state has no real lock (a `.lock.info` file only prevents some concurrent local runs).

## 3. Hands-on build

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform apply -auto-approve
terraform state list
terraform show
Get-Content terraform.tfstate   # inspect locally; DO NOT commit
terraform state show <address-from-list>
```

**Predict:** local state exists after apply; `state list` shows any managed resources (none for output-only configs). Add a `terraform_data` resource first if the list is empty:

```hcl
resource "terraform_data" "state_demo" { input = { project = var.project } }
```

Re-apply, then `state list` shows `terraform_data.state_demo`.

## 4. Real-time task

**Task:** Prove state = identity.
1. Apply a `terraform_data`.
2. Copy `terraform.tfstate` to `backup.tfstate`.
3. `terraform state rm terraform_data.state_demo` (forget it).
4. `terraform plan` — Terraform wants to **create** it again (it forgot).
5. Restore by copying `backup.tfstate` back and re-run `plan` — no create.

Acceptance: you can explain forget vs destroy with evidence, and confirm `state rm` did not delete a real object (here it's local, but the principle holds).

## 5. Mini-project

`practicals/17-state/`:
- Two `terraform_data` resources.
- Apply, then `terraform state show` each and save the output (redacted) as evidence.
- Run `terraform show -json` and extract `terraform_version`, `serial`, `lineage` with `ConvertFrom-Json`.
- Document what `serial` and `lineage` mean.

Deliverable: a short evidence file describing addresses, serial, and lineage.

## 6. Break/fix lab

**Fault:** delete `terraform.tfstate` after applying, then `terraform plan`.

**Symptom:** plan proposes to **create** resources that already exist (Terraform has no memory). A real cloud apply would then fail with "already exists" or duplicate resources.

**Diagnosis:** `state list` returns empty; compare to the known resources.

**Root cause:** state (the identity map) was lost.

**Fix (lab):** restore from `terraform.tfstate.backup` or re-apply (cloud-free). In production the fix is restore from the versioned remote backend / backups (Day 17, Day 18).

## 7. Plan reasoning

Predict: after `state rm`, `plan` shows `+` creates (forgot). After restoring state, `plan` shows no changes. If drift exists, refresh shows propose-to-change-to-match-config or, with `refresh-only`, propose-to-update-state. Distinguish these.

## 8. Production notes

- **Treat state as a secret** — encrypt at rest, restrict reads, redact before sharing.
- **Remote + locked + versioned** is mandatory for teams (Day 17).
- **Never edit state by hand**; use `state mv`/`import`/`moved`.
- **Back up before risky state ops** — `terraform state pull > backup` (but store securely, never in git).
- Losing state = losing the map; recovery depends on backups/versioning.

## 9. Interview practice (answer aloud)

1. **Q:** What does Terraform state contain?
   **A:** The mapping from config addresses to real object IDs, cached attributes, dependency metadata, schema versions, plus `serial` and `lineage`.
2. **Q:** Why is state sensitive?
   **A:** It can hold plaintext secrets and full resource attributes; compromise means credential/data exposure.
3. **Q:** What is state locking?
   **A:** A mechanism to prevent concurrent writes that corrupt state; provided by remote backends (S3 lockfile/DynamoDB, AzureRM, GCS).
4. **Q:** Difference between `state rm` and `destroy`?
   **A:** `state rm` forgets the resource (real object remains, now unmanaged); `destroy` deletes the real object and removes it from state.
5. **Q (scenario):** An apply was interrupted and state is out of sync with reality. First steps?
   **A:** Don't blindly re-apply. Inspect `state list`/`show`, check the remote lock, run `plan -refresh-only` to see drift, and reconcile with `import`/`state mv`/recovery from versioned backups.

## 10. Exit criteria & self-assessment

- [ ] Explained state contents and purpose.
- [ ] Inspected state safely via CLI.
- [ ] Demonstrated forget vs create with `state rm`.
- [ ] Explained sensitivity and locking.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 15](./day-15-dependency-graph.md) · Next: [Day 17 — Remote State](./day-17-remote-state.md)
- Lab: [`../labs/00-local-basics/`](../labs/00-local-basics/)
