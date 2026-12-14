# Day 05 — Resources

| Field | Value |
|---|---|
| **Day** | 05 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–04. |
| **Cost** | None (cloud-free `terraform_data` in `labs/00-local-basics`; optionally a `null_resource`). |
| **Working dir** | `labs/00-local-basics` |

## 1. Learning objectives

By the end you can:
1. Declare resources, reference their attributes, and explain how references create dependencies.
2. Explain resource addresses and why renaming a block recreates a resource.
3. Use `lifecycle` basics and understand `terraform_data` as a provider-free resource.
4. Explain the difference between a resource and a data source.

## 2. Concept

### Resource anatomy

```hcl
resource "terraform_data" "app" {
  input = {
    name = "demo-app"
    env  = "dev"
  }
}
```

- `resource` = block type.
- `"terraform_data"` = resource *type* (which provider implements it — here, Terraform's builtin).
- `"app"` = local *name* (label).
- Address = `terraform_data.app`.

`terraform_data` is built into Terraform (no provider): it stores an `input` value in state and can trigger `provisioners`/`triggers_replace`. Perfect for learning resource semantics with zero cloud cost.

### Referencing attributes (implicit dependency)

```hcl
resource "terraform_data" "app" {
  input = "demo"
}

output "app_id" {
  value = terraform_data.app.id   # reference => Terraform knows app must exist first
}
```

Any reference `TYPE.NAME.ATTRIBUTE` creates a **dependency edge**. This is why file order doesn't matter.

### Resource address = identity (misconception #1)

Terraform tracks resources **by address**, not by the underlying name. If you rename `terraform_data.app` → `terraform_data.application`, Terraform sees a *different* resource: it plans to **destroy** the old and **create** the new — even if the config inside is identical. Use a `moved` block (Day 23) to tell Terraform it's the same object.

### Resource vs data source (misconception #2)

| | `resource` | `data` |
|---|---|---|
| Purpose | manage lifecycle | read existing |
| Plan symbol | `+ ~ -` | `<=` (read) |
| Destroy | deletes object | nothing to delete |
| Example | create a bucket | look up the caller account |

A data source never creates; it queries. A resource owns.

### `lifecycle` basics

```hcl
resource "terraform_data" "app" {
  input = "demo"

  lifecycle {
    create_before_destroy = true     # create replacement before destroying old
    prevent_destroy       = true     # plan fails if a destroy is proposed
    ignore_changes        = [input]  # don't react to drift on input
  }
}
```

Full lifecycle treatment is Day 48; here just recognize the block.

## 3. Hands-on build

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform validate
terraform plan
```

Now extend the lab: add a real `terraform_data` resource so you can see a create/update/destroy cycle.

```hcl
resource "terraform_data" "demo" {
  input = {
    project = var.project
    names   = local.names
  }
}

output "demo_id" {
  value = terraform_data.demo.id
}
```

**Predict:** `+ terraform_data.demo` create; `demo_id` becomes known after apply. Then run `apply`, change `var.project`, run `plan` again — you should see `~ update in place` (because `terraform_data.input` is not force-new). Explain why it's not `-/+`.

## 4. Real-time task

**Task:** Demonstrate that **renaming the address recreates**.
1. Apply the resource above.
2. In one commit, rename `terraform_data.demo` → `terraform_data.application` (also update the output reference).
3. `terraform plan` and **record** the `- terraform_data.demo` / `+ terraform_data.application` result.
4. Fix it with a `moved` block (preview for Day 23):

```hcl
moved {
  from = terraform_data.demo
  to   = terraform_data.application
}
```

5. Re-run `plan` — it should say `has moved` with no destroy/create.

Acceptance: you can articulate "address change ≠ resource change" with evidence from both plans.

## 5. Mini-project

Create `practicals/08-resource-lifecycle/main.tf` with three chained `terraform_data` resources (A → B → C) where B references A's `id` and C references B's. Then:
- Run `plan` and confirm creation order A, B, C in the graph.
- `terraform graph` and inspect the DOT edges.
- Destroy and confirm reverse order isn't guaranteed by Terraform (it parallelizes where safe), but dependencies are respected.

Requirements: `fmt -check`, `validate`, `plan`, `apply`, `destroy` all succeed; no cloud resources.

## 6. Break/fix lab

**Fault:** reference a nonexistent resource: `value = terraform_data.does_not_exist.id`.

**Symptom:** `Reference to undeclared resource` with the address and a suggestion.

**Diagnosis:** `terraform validate` points at the reference; check the resource name spelling.

**Root cause:** the referenced address isn't declared (typo or renamed).

**Fix:** correct the name or add the resource. Re-run `validate` + `plan`.

## 7. Plan reasoning

Write, then verify:
- On first apply: `+` for each new resource, in dependency order.
- Changing `input`: `~` update in place (no replacement).
- Renaming address without `moved`: `-` old, `+` new.
- Renaming with `moved`: "has moved", no destroy/create.
This four-way prediction is a core interview talking point.

## 8. Production notes

- **Never rename addresses casually** — always use `moved` to protect stateful resources.
- Use `prevent_destroy` on databases/buckets with data; it turns an accidental destroy into a hard plan error.
- `terraform_data` is great for controlled orchestration triggers but is not a replacement for real resources.
- Tag every real resource (use the `modules/tags` conventions) for cost/ownership.

## 9. Interview practice (answer aloud)

1. **Q:** What makes two resource blocks "the same" resource to Terraform?
   **A:** The address (type + name) matching state. The config content doesn't define identity; the address does.
2. **Q:** Why does renaming a block cause replacement?
   **A:** Terraform sees the old address disappear and a new one appear, so it plans destroy+create. `moved` remaps the old address to the new one to avoid it.
3. **Q:** Resource vs data source?
   **A:** Resource manages lifecycle (create/update/delete); data source only reads existing objects and never modifies them.
4. **Q:** What does `prevent_destroy` do?
   **A:** It makes a plan that would destroy the resource fail, forcing a human to remove the guard intentionally.
5. **Q (scenario):** A teammate renames `aws_db_instance.primary` → `aws_db_instance.main` and opens a PR. Review comment?
   **A:** Block it — without a `moved` block this forces DB replacement (data loss). Require a `moved` block and a plan showing `has moved`, not `-/+`.

## 10. Exit criteria & self-assessment

- [ ] Declared and referenced a resource with an implicit dependency.
- [ ] Demonstrated address-rename recreation.
- [ ] Fixed it with `moved`.
- [ ] Explained resource vs data source.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 04](./day-04-providers.md) · Next: [Day 06 — Variables](./day-06-variables.md)
- Practical: [`../practicals/04-mini-module/`](../practicals/04-mini-module/)
