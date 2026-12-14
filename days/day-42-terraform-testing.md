# Day 42 — Terraform Testing

| Field | Value |
|---|---|
| **Day** | 42 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–20; Terraform ≥ 1.6 (native `terraform test`). |
| **Cost** | `terraform test` in `labs/00-local-basics` uses no cloud; plan-only tests can be free if destroyed. |
| **Working dir** | `labs/00-local-basics` |

## 1. Learning objectives

By the end you can:
1. Write native `terraform test` (`.tftest.hcl`) assertions.
2. Use `plan`-only tests for cheap validation and `apply` tests for integration.
3. Decide when to use `terraform test` vs Terratest vs Checkov.
4. Wire tests into CI.

## 2. Concept

### Native `terraform test`

A test file (`main.tftest.hcl`) runs one or more `run` blocks. The repo already has one that passes:

```hcl
run "name_is_prefixed" {
  command = plan

  assert {
    condition     = startswith(local.name, "local-basics")
    error_message = "name must be prefixed with local-basics"
  }
}
```

Run:

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform test
# Success! 1 passed, 0 failed.
```

### run block types

| Field | Effect |
|---|---|
| `command = plan` | evaluate config/plan only (fast, no cloud resources) |
| `command = apply` | actually apply (integration; real resources/cost) |
| `variables {}` | override inputs per run |
| `assert {}` | condition + error message |
| `expect_failures = [...]` | assert a validation fails (test your variable validations!) |

Example testing a validation:

```hcl
run "rejects_bad_environment" {
  command = plan
  variables { environment = "production-ish" }
  expect_failures = [var.environment]
}
```

### Three testing layers

| Layer | Tool | What it proves |
|---|---|---|
| Static | `terraform validate`, `tflint`, `checkov` | syntax/types/security |
| Unit-ish | `terraform test` (plan) | logic, conditionals, validations, outputs |
| Integration | `terraform test` (apply) / Terratest | real apply/destroy, cross-resource |

### Common misconceptions

- **"`terraform test` replaces all other testing."** It complements lint/security/integration; it's not a security scanner.
- **"Apply tests are free."** They create real resources (and cost) unless you use mocks/plan or destroy cleanly.
- **"Tests can't check validations."** `expect_failures` does exactly that.

## 3. Hands-on build

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform validate
terraform test
```

**Predict:** validate OK, `1 passed`. Inspect `main.tftest.hcl` and trace what the assert checks.

## 4. Real-time task

**Task:** Add a second test.
1. Add a `run` block asserting an output (e.g., a computed tag/name).
2. Add a second block using `expect_failures` against an invalid variable value.
3. `terraform test` → both pass.

Acceptance: 2+ passing tests, including a negative (validation) test.

## 5. Mini-project

Test a module (`modules/naming`):
- Plan-only test with representative inputs → assert generated names.
- `expect_failures` for an invalid environment.
- Add to CI test job.

Deliverable: `modules/naming/main.tftest.hcl` passing locally and in CI.

## 6. Break-fix lab

**Fault:** a test asserts `startswith(local.name, "prod")` but the module prefixes with the environment var.

**Symptom:** `terraform test` fails with your `error_message`.

**Diagnosis:** read the failing assert; print the computed value (add a temporary output or `-verbose`).

**Root cause:** assertion hardcoded a value instead of matching the actual input/logic.

**Fix:** assert against the correct computed expression (e.g., `startswith(local.name, var.environment)`), not a literal.

## 7. Plan reasoning

Testing doesn't change infra, but `command = apply` tests **do** — plan the test suite's resource footprint (prefer plan-only; isolate apply tests and destroy). Predict which runs contact AWS.

## 8. Production notes

- **Layer tests**: static + plan-level unit in CI on every PR; apply/integration nightly.
- **`expect_failures`** to lock in variable validations.
- **Pin provider versions** so tests are reproducible.
- **Keep apply-tests isolated** (own state/workspace, destroy on completion).
- **Cost**: plan tests free; apply tests billed — gate them.

## 9. Interview practice (answer aloud)

1. **Q:** What is `terraform test`?
   **A:** Native test framework (≥1.6) running `.tftest.hcl` files with plan/apply runs and assertions/`expect_failures`.
2. **Q:** plan vs apply tests?
   **A:** Plan tests are fast/cheap and check logic/validations; apply tests create real resources for integration.
3. **Q:** How do you test variable validations?
   **A:** `expect_failures = [var.x]` with an invalid input in a run block.
4. **Q:** Terraform test vs Terratest?
   **A:** Native test for config logic/asserts in HCL; Terratest (Go) for complex multi-module integration and external checks.
5. **Q (scenario):** A module test passes locally but fails in CI. Likely reasons?
   **A:** Provider/version drift, missing lock file, different Terraform version, or environment-dependent variables — pin versions and re-init.

## 10. Exit criteria & self-assessment

- [ ] Ran the existing test (1 passed).
- [ ] Added passing positive + negative tests.
- [ ] Tested a module and wired to CI.
- [ ] Explained the testing layers.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 41](./day-41-ci-cd.md) · Next: [Day 43 — Linting and Security](./day-43-linting-and-security.md)
- Reference: [`../labs/00-local-basics/main.tftest.hcl`](../labs/00-local-basics/main.tftest.hcl)
