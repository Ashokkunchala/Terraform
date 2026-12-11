# Practical 03 — Conditionals & Expressions

## Goal
Use ternary conditionals, for-expressions, filtering, and conditional merges.

## Run
```bash
terraform init -backend=false
terraform fmt -recursive
terraform validate
terraform plan
terraform plan -var='environment=prod' -var='enable_monitoring=true'
terraform apply -auto-approve -var='environment=prod' -var='enable_monitoring=true'
terraform output
terraform destroy -auto-approve
```

## Try
1. Switch `environment` dev->prod: observe `target_count` and `log_retention_days`.
2. Toggle `enable_monitoring` true/false: observe tags.
3. Add a new instance with size `large` in `instances` and confirm filter output.

## Real-world uses
- Prod gets Multi-AZ/more replicas; dev gets smaller/cheaper.
- Enable alarms/logging only in prod.
- Build tags/names dynamically from inputs.

## Next
See `days/day-09-expressions.md`, `days/day-10-for-expressions.md`, `days/day-14-dynamic-blocks.md`.
