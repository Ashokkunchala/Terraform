# Day 02 — CLI Workflow

| Field | Value |
|---|---|
| **Day** | 02 / 60 |
| **Level** | L0 — Setup & safe workflow |
| **Time** | 60–90 min |
| **Prerequisites** | Day 01 complete; Terraform CLI; repo cloned. |
| **Cost** | None (cloud-free lab). |
| **Working dir** | `labs/00-local-basics` |

## 1. Learning objectives

By the end you can:
1. Run the full command lifecycle and explain what each command reads/writes.
2. Use inspection commands (`show`, `state`, `providers`, `graph`, `console`) to debug without applying.
3. Save and apply a plan file safely, and explain why saved-plan apply is best practice.
4. Explain exit codes and automation flags (`-input=false`, `-no-color`, `TF_IN_AUTOMATION`).

## 2. Concept

### The lifecycle, in detail

```bash
terraform init            # download providers/modules, configure backend
terraform fmt -recursive  # canonical formatting (changes files, exits 0)
terraform validate        # static check; needs init first for providers
terraform plan -out=tfplan # compute diff, save it
terraform show tfplan      # human-readable saved plan
terraform apply tfplan     # execute EXACTLY the saved plan
terraform destroy          # tear down managed resources
```

**Why save the plan?** `apply tfplan` applies *exactly* what was reviewed — no recompute between review and apply. This is the backbone of safe CI/CD (Day 41).

### Command reference (the ones you must know cold)

| Command | Purpose | Notable flags |
|---|---|---|
| `init` | Install providers/modules, set backend | `-backend=false` (validate only), `-upgrade`, `-reconfigure`, `-migrate-state` |
| `fmt` | Canonical format | `-check` (fail if unformatted), `-recursive`, `-diff` |
| `validate` | Static validation | `-no-color` |
| `plan` | Preview changes | `-out=FILE`, `-var`, `-var-file`, `-target` (avoid), `-refresh=false`, `-destroy`, `-detailed-exitcode` |
| `apply` | Execute | `FILE`, `-auto-approve` (never in prod), `-replace=ADDR` |
| `destroy` | Remove managed objects | `-target`, `-auto-approve` |
| `show` | Render state/plan | `-json` |
| `state list` | List addresses in state | — |
| `state show ADDR` | Show one resource | — |
| `state mv` | Move address (prefer `moved` block) | — |
| `state rm` | Forget a resource (does **not** delete cloud object) | — |
| `providers` | Show provider requirements | `lock`, `mirror` |
| `graph` | Emit DOT dependency graph | `-type=plan` |
| `console` | Evaluate expressions interactively | — |
| `import` | Adopt existing resource | used with `-var`/`-var-file` |
| `refresh` | Update state from real API | `refresh-only` plan is safer |
| `test` | Run native tests (`*.tftest.hcl`) | `-verbose` |

### `-detailed-exitcode`

`terraform plan -detailed-exitcode` returns:
- `0` = no changes,
- `1` = error,
- `2` = changes present.

This is how CI decides whether to comment "plan has changes" (Day 42/41).

### Automation flags

- `-input=false` — never prompt (fails instead). Required in CI.
- `-no-color` — stable logs.
- `TF_IN_AUTOMATION=true` — hints to Terraform output that it runs in automation.
- `-lock-timeout=60s` — wait for a state lock instead of failing immediately.

## 3. Hands-on build

```bash
cd labs/00-local-basics
terraform init -backend=false -input=false -no-color
terraform fmt -check -recursive      # exits 0 when clean
terraform validate -no-color
terraform plan -out=tfplan -no-color
terraform show tfplan
terraform apply tfplan
terraform state list
terraform output
terraform graph | Out-File -Encoding ascii graph.dot   # PowerShell
terraform destroy -auto-approve
```

**Predict:** `plan -out` writes a binary `tfplan`; `apply tfplan` prints the outputs added; `state list` shows any managed addresses (none for pure locals — outputs are not resources).

Try the console (safe, read-only evaluation):

```bash
terraform console
> upper("demo")
"DEMO"
> 1 + 2
3
exit
```

## 4. Real-time task

**Task:** Build a "dry-run gate" you will reuse in CI.
1. `terraform plan -detailed-exitcode -no-color; echo "exit=$LASTEXITCODE"`
2. Change a local value, re-run, confirm exit **2**.
3. Revert, re-run, confirm exit **0**.

Acceptance: you can explain to a teammate how a pipeline uses exit code 2 to detect pending changes without parsing text.

## 5. Mini-project

In `practicals/00-hello-tf/` (from Day 01), add a `-detailed-exitcode` check script `plan.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
terraform init -backend=false -input=false >/dev/null
set +e
terraform plan -detailed-exitcode -input=false -no-color >/dev/null
code=$?
set -e
case "$code" in
  0) echo "No changes" ;;
  2) echo "Changes pending" ;;
  *) echo "Plan error (code $code)"; exit "$code" ;;
esac
```

Document the three exit codes. This becomes reusable in Day 41.

## 6. Break/fix lab

**Fault:** run `terraform apply` *without* running `init` first in a fresh clone of a root that needs a provider.

**Symptom:** `Error: Backend initialization required` / `Required plugins are not installed`.

**Diagnosis:** Terrafom tells you to run `terraform init`. Confirm with `terraform providers` (empty/failing).

**Root cause:** providers/backend aren't initialized; `.terraform/` is absent (and gitignored).

**Fix:** `terraform init -backend=false` then re-run. Explain why `.terraform/` is never committed.

## 7. Plan reasoning

For the saved-plan flow, predict: `plan -out=tfplan` creates a file; `apply tfplan` performs exactly that plan even if config changed after — it will warn about a stale plan only if state changed. Write down why "review saved plan, then apply that file" beats "re-run apply and hope."

## 8. Production notes

- **Never `-auto-approve` in production.** Gate on a reviewed saved plan.
- **Pin CLI version** in CI (`hashicorp/setup-terraform`) so plan formatting and behaviour are stable.
- **`state rm` does not delete the real object** — it only removes it from state. Use with care.
- **`-target` is a scalpel, not a workflow** — it leaves the rest of the graph unapplied and can mask drift. Use only for recovery.
- All commands here are free; AWS commands later may bill.

## 9. Interview practice (answer aloud)

1. **Q:** Why apply a saved plan file instead of `terraform apply`?
   **A:** It applies exactly the reviewed diff; no recompute between review and execution. It closes the window where config/state changes between plan and apply.
2. **Q:** What does `-detailed-exitcode` return and why useful?
   **A:** 0 no changes, 1 error, 2 changes. CI uses 2 to detect drift/pending changes without parsing text.
3. **Q:** Difference between `state rm` and `destroy`?
   **A:** `destroy` deletes the real resource and removes it from state. `state rm` only forgets it in state; the real object stays (now unmanaged).
4. **Q:** When would you use `terraform graph`?
   **A:** To visualize dependency ordering and spot cycles or unexpected dependencies during debugging.
5. **Q (scenario):** A pipeline prompts for input and hangs. Fix?
   **A:** Add `-input=false` (and pass `-var-file`/`-var`). In automation, missing inputs should fail fast, not block.

## 10. Exit criteria & self-assessment

- [ ] Ran the full lifecycle including saved-plan apply.
- [ ] Used `show`, `state list`, `graph`, `console`.
- [ ] Demonstrated exit code 0 vs 2.
- [ ] Explained why `.terraform/` and `tfplan` are gitignored.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 01](./day-01-foundations.md) · Next: [Day 03 — HCL Syntax](./day-03-hcl-syntax.md)
- Cheat sheet: [`../references/terraform-command-cheatsheet.md`](../references/terraform-command-cheatsheet.md)
