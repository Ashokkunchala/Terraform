# Day 33 — RDS

| Field | Value |
|---|---|
| **Day** | 33 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 25–32; AWS sandbox. |
| **Cost** | RDS bills **hourly per instance + storage + backups**; Multi-AZ roughly doubles instance cost. Destroy after practice. |
| **Working dir** | `projects/02-ecs-platform` (`database.tf`) |

## 1. Learning objectives

By the end you can:
1. Provision a private-subnet RDS instance with a security group that only allows the app.
2. Enable encryption, backups, Multi-AZ, deletion protection, and a final snapshot.
3. Manage the master password safely (Secrets Manager / `manage_master_user_password`).
4. Predict replacement risk on DB attributes — the highest-stakes plan in Terraform.

## 2. Concept

### Production RDS resource

```hcl
resource "aws_db_instance" "main" {
  identifier     = "app-db"
  engine         = "mysql"
  engine_version = "8.0"
  instance_class = "db.t3.small"

  allocated_storage     = 20
  max_allocated_storage = 100          # storage autoscaling
  storage_encrypted     = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false

  multi_az            = true
  backup_retention_period = 7
  deletion_protection = true
  skip_final_snapshot = false
  final_snapshot_identifier = "app-db-final"

  manage_master_user_password = true   # AWS manages the secret in Secrets Manager
}
```

### Subnet group + SG (private only)

```hcl
resource "aws_db_subnet_group" "main" {
  name       = "app-db-subnets"
  subnet_ids = module.vpc.private_subnets
}

resource "aws_security_group" "db" {
  name   = "app-db-sg"
  vpc_id = module.vpc.vpc_id
  ingress {
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]   # only the app
  }
}
```

### Password handling (misconception #1)

Never hardcode `password` in code or tfvars. Use `manage_master_user_password = true` (AWS stores/rotates it in Secrets Manager) and read it at runtime from the app. If you must set it, pass via a secret manager/data source, not a committed file. The password is still in state if set manually.

### The replacement trap (misconception #2)

Many `aws_db_instance` attribute changes force **replacement** (`-/+`) = **data loss**. Notably:
- `engine` (MySQL→Postgres), `db_name` (sometimes), `storage_encrypted` toggling,
- `identifier` rename changes identity,
- moving to a different subnet group/engine major may force it.
Always `prevent_destroy` and read the plan symbol. Prefer Blue/Green or snapshot+restore for engine changes.

### Common misconceptions

- **"Multi-AZ is a read replica."** No — Multi-AZ is a synchronous standby for failover; read replicas are separate for scaling reads.
- **"`skip_final_snapshot = true` is fine."** For prod, false + a snapshot identifier protects against accidental data loss.
- **"Deletion protection prevents Terraform destroy."** It blocks deletion until disabled — Terraform will fail; that's the intended guard.

## 3. Hands-on build

Read `projects/02-ecs-platform/database.tf`. Plan the project (no apply unless sandbox):

```bash
cd projects/02-ecs-platform
terraform init -backend=false
terraform validate
terraform plan    # review DB: private, encrypted, Multi-AZ, deletion protection
```

**Predict:** subnet group `+1`, DB SG `+1`, DB instance `+1` with `multi_az`, `storage_encrypted`, `deletion_protection=true`, `final_snapshot_identifier`. Cost: highest single resource in the stack.

## 4. Real-time task

**Task:** Verify production DB safety settings.
1. Apply in a sandbox (small class `db.t3.micro`, single-AZ to save cost).
2. `aws rds describe-db-instances --db-instance-identifier <id>` and confirm `StorageEncrypted=true`, `PubliclyAccessible=false`, `DeletionProtection`.
3. Try `terraform destroy` — it should fail due to deletion protection (prove the guard).
4. Disable protection intentionally, then destroy (and delete the final snapshot).

Acceptance: guard demonstrated; you can explain what would happen in prod.

## 5. Mini-project

Add a read replica for read scaling:
- `aws_db_instance` `replicate_source_db = aws_db_instance.main.identifier`.
- Document that replicas are for read scaling, Multi-AZ is for failover.
- Destroy both after practice.

Deliverable: plan showing primary + replica, with a note on cost.

## 6. Break/fix lab

**Fault:** change `storage_encrypted` from `false` to `true` on an existing unencrypted DB.

**Symptom:** plan shows `-/+` (replacement) for the DB.

**Diagnosis:** plan shows the forced replacement; the attribute is immutable post-creation.

**Root cause:** encryption can't be enabled in place for existing RDS.

**Fix:** snapshot the DB, restore to a new encrypted DB (migration), update the app, then cut over — never apply the replacement blindly.

## 7. Plan reasoning

Predict which changes are safe (`~`): `backup_retention_period`, `instance_class` (in-place with downtime), `max_allocated_storage`, `multi_az` (in-place-ish). Which are dangerous (`-/+`): `engine`, `db_name`, `storage_encrypted` toggle, some subnet changes. Write a table, then verify with `plan` on a scratch instance.

## 8. Production notes

- **Private subnets only**; SG allows only the app SG on the DB port.
- **Encryption + backups + Multi-AZ + deletion protection + final snapshot** for prod.
- **Secrets**: `manage_master_user_password = true`; never commit passwords.
- **Cost**: Multi-AZ ~2×; right-size; use Aurora for scale/heavy workloads.
- **`prevent_destroy`** on the DB resource to block accidental deletion.

## 9. Interview practice (answer aloud)

1. **Q:** How do you avoid hardcoding the RDS password?
   **A:** `manage_master_user_password = true` (Secrets Manager) or inject from a secret manager; never commit tfvars with passwords.
2. **Q:** Which changes force RDS replacement?
   **A:** Engine, db_name, encryption toggle, identifier/identity changes — any `-/+` on a DB means data-migration territory.
3. **Q:** Multi-AZ vs read replica?
   **A:** Multi-AZ = synchronous standby for HA/failover; read replica = async copy for read scaling.
4. **Q:** How do you protect a prod DB from accidental destroy?
   **A:** `deletion_protection = true`, `prevent_destroy` lifecycle, final snapshot, and backup retention.
5. **Q (scenario):** A plan wants to replace the production DB for an engine upgrade. Safe approach?
   **A:** Use RDS Blue/Green or snapshot+restore to a new instance, test, then cut over DNS/app config; never apply the forced replacement directly.

## 10. Exit criteria & self-assessment

- [ ] Built private RDS with SG scoped to the app.
- [ ] Enabled encryption/backups/Multi-AZ/deletion protection.
- [ ] Managed the password via Secrets Manager.
- [ ] Predicted replacement attributes.
- [ ] Destroyed sandbox DB.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 32](./day-32-s3-production.md) · Next: [Day 34 — Lambda](./day-34-lambda.md)
- Reference: [`../projects/02-ecs-platform/database.tf`](../projects/02-ecs-platform/database.tf)
