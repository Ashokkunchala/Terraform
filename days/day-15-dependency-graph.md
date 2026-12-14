# Day 15 — Dependency Graph

| Field | Value |
|---|---|
| **Day** | 15 / 60 |
| **Level** | L1 — HCL & Terraform fundamentals |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–14; Graphviz `dot` optional for images. |
| **Cost** | None. |
| **Working dir** | `labs/00-local-basics` |

## 1. Learning objectives

By the end you can:
1. Explain how Terraform builds a directed acyclic graph (DAG) from references.
2. Use `terraform graph` to inspect dependencies and spot cycles.
3. Distinguish implicit dependencies (references) from explicit (`depends_on`).
4. Predict parallelism and creation/destruction order from the graph.

## 2. Concept

### The DAG

Terraform parses every reference `TYPE.NAME.attr` and builds a graph where:
- **nodes** = resources, data sources, providers, outputs, variables, locals.
- **edges** = "depends on".

It's **acyclic** — if you create a cycle, `plan` fails (`Cycle: ...`). Execution respects edges and runs independent nodes in **parallel**.

### Implicit vs explicit dependencies

```hcl
# implicit: B references A's attribute => edge A -> B
resource "terraform_data" "a" { input = "a" }
resource "terraform_data" "b" { input = terraform_data.a.id }

# explicit: no shared attribute, but B must wait for A
resource "terraform_data" "c" {
  input      = "c"
  depends_on = [terraform_data.a]
}
```

Prefer implicit (visible in data flow). Use `depends_on` only for hidden/runtime dependencies.

### Visualizing

```bash
terraform graph                      # DOT text on stdout
terraform graph -type=plan           # graph of the plan
terraform graph | Out-File graph.dot # PowerShell
# with Graphviz installed:
dot -Tpng graph.dot -o graph.png
```

A DOT edge `a -> b` means **a must be created before b** (b depends on a).

### Reading order

- **Create:** dependencies first (edge direction).
- **Destroy:** reverse dependency order (dependents destroyed first).
- **Parallel:** independent branches run concurrently — faster but can surface rate limits/ordering bugs.

### Common misconceptions

- **"File order controls execution."** No — the graph does.
- **"`depends_on` is always safer."** It serializes work and hides dependencies, slowing plans and masking design issues.
- **"Independent resources run in order."** They run in parallel; don't rely on incidental ordering.

## 3. Hands-on build

```bash
cd labs/00-local-basics
terraform init -backend=false
terraform validate
terraform graph | Out-File -Encoding ascii graph.dot
Get-Content graph.dot   # inspect edges (PowerShell)
```

Add a three-node chain and re-graph:

```hcl
resource "terraform_data" "a" { input = "a" }
resource "terraform_data" "b" { input = terraform_data.a.id }
resource "terraform_data" "c" { input = terraform_data.b.id }
```

**Predict:** edges `a -> b -> c`; create order a, b, c; destroy order c, b, a. Confirm in the DOT output and by watching apply output order.

## 4. Real-time task

**Task:** Find a hidden dependency and replace `depends_on` with a reference.
1. Write two resources with `depends_on` but no shared attribute.
2. Refactor so one references the other's attribute, removing `depends_on`.
3. Confirm the graph still has the edge and the plan order is unchanged.

Acceptance: you can show the DAG edge exists via reference (preferred) rather than `depends_on`.

## 5. Mini-project

`practicals/16-dependency-graph/`:
- Model a network → subnet → instance chain using `terraform_data`.
- Add an independent "logging" resource with no edges.
- Graph it; identify the independent node (should run in parallel).
- Destroy and observe independent node ordering is not guaranteed relative to the chain.

Deliverable: `graph.dot` + a written explanation of nodes, edges, and parallel branches.

## 6. Break/fix lab

**Fault:** introduce a cycle:

```hcl
resource "terraform_data" "x" { input = terraform_data.y.id }
resource "terraform_data" "y" { input = terraform_data.x.id }
```

**Symptom:** `Error: Cycle: terraform_data.x, terraform_data.y`.

**Diagnosis:** read the cycle path; identify the mutual reference.

**Root cause:** each resource depends on the other — no valid topological order.

**Fix:** break one reference (make one input static, or move shared data to a `local`/data source). Re-validate.

## 7. Plan reasoning

Given a chain a→b→c plus parallel d:
- Creates: a before b before c; d can start immediately.
- Destroy: c before b before a; d independent.
Predict the apply log ordering for the chain; note d's position may vary. Then run and compare.

## 8. Production notes

- **Fewer, meaningful edges = faster plans.** Over-`depends_on` serializes everything.
- **Cycles usually indicate a modeling error** — extract shared values into locals/data sources instead of mutual references.
- **Destroy order matters for stateful resources** — dependents (e.g., attachments) must go before the things they attach to.
- Graph inspection is a first-line debugging tool for "why is this created before that?" incidents.

## 9. Interview practice (answer aloud)

1. **Q:** How does Terraform decide creation order?
   **A:** It builds a DAG from references; nodes with no unmet dependencies run (in parallel), respecting edges.
2. **Q:** Implicit vs explicit dependency?
   **A:** Implicit comes from an attribute reference (preferred, visible); explicit is `depends_on` for hidden/runtime needs.
3. **Q:** What does a cycle error mean?
   **A:** Mutual dependency with no valid order; break one edge or extract shared data.
4. **Q:** How do you visualize dependencies?
   **A:** `terraform graph` (DOT), optionally rendered with `dot`.
5. **Q (scenario):** An IAM policy must exist before a workload starts but there's no attribute reference. Solution?
   **A:** Add a justified `depends_on` from the workload to the policy attachment, or reference an attribute to create an implicit edge.

## 10. Exit criteria & self-assessment

- [ ] Built and inspected a dependency graph.
- [ ] Explained implicit vs explicit dependencies.
- [ ] Predicted parallel vs ordered operations.
- [ ] Diagnosed a cycle.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 14](./day-14-dynamic-blocks.md) · Next: [Day 16 — State Fundamentals](./day-16-state-fundamentals.md)
- Lab: [`../labs/00-local-basics/`](../labs/00-local-basics/)
