# Practical 02 — for_each vs count

## Goal
See why `for_each` is safer than `count` for named resources.

## Run
```bash
terraform init -backend=false
terraform fmt -recursive
terraform validate
terraform plan
terraform apply -auto-approve
terraform state list
```

## Key experiment (the important one)
1. Apply with defaults.
2. Remove `"beta"` from `count_names` (middle item) and run `terraform plan`.
   - Observe: count-based resources SHIFT indexes (gamma becomes index 1) => destroy/recreate.
3. Reset. Now disable/remove a service in the `services` map and plan.
   - Observe: only that keyed resource changes; others keep stable addresses.

## Takeaway
- Use `count` for "N identical copies".
- Use `for_each` for named resources. Stable keys prevent accidental replacement.
- Real-world impact: index shift can destroy/recreate prod resources (bad).
