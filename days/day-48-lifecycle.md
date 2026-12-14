# Day 48 — Lifecycle Rules and Disaster Recovery

| Field | Value |
|---|---|
| **Day** | 48 / 60 |
| **Level** | L4 — Production operations |
| **Time** | 60–90 min |
| **Prerequisites** | Days 05, 17, 33. |
| **Cost** | Backups/snapshots/storage modest; use small resources and destroy. |
| **Working dir** | repo root / `modules/database` |

## 1. Learning objectives

By the end you can:
1. Use `lifecycle` meta-arguments: `prevent_destroy`, `create_before_destroy`, `ignore_changes`, `replace_triggered_by`.
2. Design data durability (RDS backups, snapshots, S3 versioning, cross-region) in Terraform.
3. Explain RTO/RPO trade-offs and map them to Terraform choices.
4. Avoid the trap of `prevent_destroy` blocking legitimate teardown.

## 2. Concept

### lifecycle meta-arguments

| Argument | Use |
|---|---|
| `create_before_destroy` | zero-downtime replacement (certs, ASGs, LTs) |
| `prevent_destroy` | guard stateful critial resources (RDS, S3 with data) |
| `ignore_changes` | let external systems own a field (e.g., `desired_count` with autoscaling) |
| `replace_triggered_by` | force replacement when a related resource changes |
| `precondition` / `postcondition` | assert invariants |

```hcl
resource "aws_db_instance" "app" {
  identifier          = "app-db"
  engine              = "postgres"
  instance_class      = "db.t3.micro"
  allocated_storage   = 20
  backup_retention_period = 7
  skip_final_snapshot = false
  final_snapshot_identifier = "app-db-final"

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [password]   # managed via Secrets Manager rotation
  }
}
```

### DR building blocks in Terraform

| Control | Purpose |
|---|---|
| RDS `backup_retention_period` + automated backups | point-in-time recovery |
| `aws_db_snapshot` / final snapshot | restore point before teardown |
| S3 versioning + cross-region replication | object durability |
| `aws_db_instance` read replica / cross-region replica | RTO reduction |
| Multi-AZ | HA (fast failover), not a backup |

### RTO/RPO mapping (misconception #1)

- **Multi-AZ RDS** = high **availability** (failover in ~60s), **not** protection against data corruption/deletion.
- **Backups/PITR** = **recovery** (RPO up to retention window).
- **Cross-region** = region-loss **DR** (RTO hours).
Pick controls to match the stated RTO/RPO; don't claim Multi-AZ is backup.

### `prevent_destroy` trap (misconception #2)

`prevent_destroy = true` blocks `terraform destroy` for that resource — good for prod data, painful for labs. Apply it to **production data stores**; in dev, parametrize (conditional lifecycle isn't allowed on all attributes — use separate modules or remove before teardown). Know that it also blocks removal from state until you remove the guard.

## 3. Hands-on build

Add safety + backup to a small DB module (or the ECS project's database):

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** enabling `backup_retention_period` and `final_snapshot_identifier` is in-place on RDS; adding `prevent_destroy` changes no infra but guards future destroy.

## 4. Real-time task

**Task:** Demonstrate backup/restore awareness.
1. Confirm RDS has `backup_retention_period > 0` and Multi-AZ as intended.
2. Take a manual snapshot: `aws rds create-db-snapshot --db-instance-identifier <id> --db-snapshot-identifier manual-1`.
3. Record the restore command (`aws rds restore-db-instance-from-db-snapshot ...`) — do **not** run a full restore if cost/time constrained; document it.

Acceptance: snapshot created and restore path documented.

## 5. Mini-project

Write a DR plan (`docs/dr-plan.md`) for the ECS/RDS stack:
- RTO/RPO targets.
- Controls (Multi-AZ, PITR, cross-region snapshot copy).
- Restore procedure with exact commands.
- Test cadence (quarterly restore drill).

Deliverable: DR plan + at least one Terraform control per RTO/RPO target.

## 6. Break-fix lab

**Fault:** `terraform destroy` fails: "Instance cannot be destroyed" due to `prevent_destroy`.

**Symptom:** destroy aborts on the RDS instance.

**Diagnosis:** error names the resource with `prevent_destroy`.

**Root cause:** lifecycle guard working as intended.

**Fix:** for a real teardown, intentionally remove/disable the guard (with approval), take a final snapshot, then destroy. Never bypass by editing state unless authorized.

## 7. Plan reasoning

Predict: adding `create_before_destroy` changes replacement order only. Adding `ignore_changes=[password]` stops password diffs. Changing `backup_retention_period` is in-place. Removing `prevent_destroy` shows no diff but allows destroy. Write and verify.

## 8. Production notes

- **Backups/PITR** for every stateful store; verify restore, don't assume.
- **Multi-AZ ≠ backup**; cross-region for region DR.
- **`prevent_destroy`** on prod data stores; document override process.
- **`create_before_destroy`** for zero-downtime swaps; **`ignore_changes`** where external systems own fields.
- **Cost**: backups/storage bill; set retention sanely.

## 9. Interview practice (answer aloud)

1. **Q:** Multi-AZ vs backups?
   **A:** Multi-AZ is HA/failover, not a backup; backups/PITR protect against corruption/deletion.
2. **Q:** When `prevent_destroy`?
   **A:** On critical stateful resources (prod RDS/S3/dynamo) to block accidental destroy; remove deliberately before teardown.
3. **Q:** `create_before_destroy` use case?
   **A:** Zero-downtime replacement, e.g., certificates, launch templates, ASGs.
4. **Q:** How do you recover a deleted RDS row/table?
   **A:** Point-in-time restore to a new instance from automated backups, then migrate data.
5. **Q (scenario):** Requirement RPO 5 min, RTO 1 hr, region loss. Design?
   **A:** PITR (5-min RPO) + cross-region read replica/snapshot copy + documented cross-region restore (≤1 hr RTO).

## 10. Exit criteria & self-assessment

- [ ] Used lifecycle meta-arguments correctly.
- [ ] Configured backups/versioning/replication.
- [ ] Mapped RTO/RPO to controls.
- [ ] Demonstrated snapshot/restore path.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 47](./day-47-drift.md) · Next: [Day 49 — Workspaces and State Boundaries](./day-49-workspaces-and-state-boundaries.md)
