# Day NN — <Topic Title>

> Copy this template for every new lesson. Delete this line and fill every section.
> Every lesson MUST contain all sections below; the acceptance criteria live in
> [`../DAILY_LESSON_STANDARD.md`](../DAILY_LESSON_STANDARD.md).

| Field | Value |
|---|---|
| **Day** | NN / 60 |
| **Level** | L0–L5 (see `../DAILY_PRACTICE_LEVELS.md`) |
| **Time** | 60–90 min |
| **Prerequisites** | previous day, tools, account/creds |
| **Cost** | none / low / medium (call out billable resources) |
| **Working dir** | exact path from repo root |

## 1. Learning objectives

By the end you can:
1. <observable outcome>
2. <observable outcome>
3. <observable outcome>

## 2. Concept

Explain the **mechanism** (how it actually works), not just the definition. Include:
- The mental model and where it sits in the Terraform lifecycle.
- A worked example with real HCL.
- The 2–3 common misconceptions and why they are wrong.
- A small comparison table where a choice exists (e.g., `count` vs `for_each`).

```hcl
# runnable example
```

## 3. Hands-on build

Exact commands in order, from the stated working directory:

```bash
terraform fmt -recursive
terraform init -backend=false
terraform validate
terraform plan
```

Show the complete configuration or a precise diff. State what the learner must predict
**before** running `plan`.

## 4. Real-time task

A realistic on-the-job task with acceptance criteria (what "done" looks like and how
to verify it with commands/console).

## 5. Mini-project

A small end-to-end build that combines today's concept with earlier days. Include
verify and cleanup steps.

## 6. Break/fix lab

A deliberate, safe, reversible fault. Include:
- Symptom (exact error or plan output).
- Diagnosis steps.
- Root cause.
- Fix.

## 7. Plan reasoning

Predict, before running: creates, in-place updates, replacements (`-/+`), destroys,
unknown values, and dependency ordering. Write your prediction, then compare.

## 8. Production notes

Cover security, state, availability, cost, rollback, and ownership where relevant.
Flag any billable resources and single points of failure.

## 9. Interview practice (answer aloud)

At least five questions, including one scenario. Provide concise answer notes.

1. **Q:** ...
   **A:** ...
2. **Q:** ...
   **A:** ...
3. **Q (scenario):** ...
   **A:** ...

## 10. Exit criteria & self-assessment

- [ ] Explained the concept without notes.
- [ ] Built/changed the configuration myself.
- [ ] Predicted the plan, then compared.
- [ ] Ran fmt/init/validate (+ test where present).
- [ ] Diagnosed the break/fix fault.
- [ ] Answered interview questions aloud.
- [ ] Verified cleanup (if cloud resources used).

Score (0–2 each): understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10
(Advance at 8/10+ with no zero on safety/cleanup.)

## Related

- Lesson standard: [`../DAILY_LESSON_STANDARD.md`](../DAILY_LESSON_STANDARD.md)
- Practice levels: [`../DAILY_PRACTICE_LEVELS.md`](../DAILY_PRACTICE_LEVELS.md)
- Index: [`./README.md`](./README.md)
