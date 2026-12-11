# Practical 05 — Rename a Resource WITHOUT Losing It (moved block)

## Real-time scenario
You created a resource with a Terraform name `app_server_old`. Now you want to rename it to `app_server` in code (clean naming/refactor) **without destroying/recreating the real resource**.

## Why this matters
If you only rename the block label, Terraform sees:
- old address deleted
- new address created
=> plan shows destroy + create (DANGEROUS for DB/S3/EC2/data).

## Best real-time way (safe)
Use a `moved` block.

### Drill (run this)
```bash
# 1) Apply the "before" state
cd practicals/05-rename-with-moved/before
terraform init -backend=false
terraform apply -auto-approve
terraform state list
terraform output

# 2) Copy state to after/ to simulate same project continuing (local demo)
cp terraform.tfstate ../after/terraform.tfstate

# 3) Go to "after" and plan
cd ../after
terraform init -backend=false
terraform plan
```

### Expected safe plan
You should see something like:
```
# terraform_data.app_server_old has moved to terraform_data.app_server
    resource "terraform_data" "app_server" {
        id     = "..."
        # (no changes)
    }

Plan: 0 to add, 0 to change, 0 to destroy.
```

### Dangerous version (what NOT to do)
Remove the `moved` block and run `terraform plan` — you will see `Plan: 1 to add, 0 to change, 1 to destroy.` That means data/resource loss risk.

### Cleanup
```bash
terraform destroy -auto-approve
```

## Real cloud examples

### A) Rename Terraform address (SAFE with moved)
```hcl
moved {
  from = aws_s3_bucket.old_name
  to   = aws_s3_bucket.logs
}
resource "aws_s3_bucket" "logs" {
  bucket = "myapp-prod-logs"   # real name unchanged
}
```

### B) Change real S3 bucket name (CANNOT in-place rename)
S3 bucket name is immutable => plan will show `-/+` replacement.
**Safe production way:** create new bucket, sync data, switch consumers/IAM/policies, verify, then destroy old (with backup and approvals). Use `prevent_destroy` on old bucket until migration done.

### C) Change only Name tag (usually safe in-place)
```hcl
tags = { Name = "new-name" }
```
Plan should show `~` in-place update. Confirm no `-/+`.

## Interview answer (perfect)
"First I clarify which 'name' changed: the Terraform resource address or the real cloud resource name. If only the Terraform address changed, I add a `moved` block from old to new and run `plan` to confirm no destroy/recreate, then apply. If the real resource name is immutable (like S3 bucket name or RDS identifier), Terraform cannot rename in place; I do a safe migration: create new resource, migrate data, cut over, verify, then decommission old. I always review plan for `-`/`-/+` and protect critical resources with `prevent_destroy`."

## Real-time drills
- [ ] Run before/after and confirm `0 add/change/destroy`.
- [ ] Remove moved block and observe destroy/create plan.
- [ ] Add `prevent_destroy` lifecycle and see protection behavior.
