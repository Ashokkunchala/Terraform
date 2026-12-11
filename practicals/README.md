# Practicals (Small Runnable Examples) — No Cloud Needed

These are small hands-on examples you can run locally to understand Terraform basics. No AWS/Azure/GCP account required.

## How to run any practical
```bash
cd practicals/<name>
terraform fmt -recursive
terraform init -backend=false
terraform validate
terraform plan
terraform apply -auto-approve    # safe: local resources only
terraform destroy -auto-approve
```

## Index
| # | Practical | What you learn | Time |
|---|---|---|---|
| 01 | [variables-locals-outputs](./01-variables-locals-outputs/) | variables, validation, locals, outputs, types | 15 min |
| 02 | [for-each-vs-count](./02-for-each-vs-count/) | count vs for_each, stable keys, maps/sets | 15 min |
| 03 | [conditions-and-dynamic](./03-conditions-and-dynamic/) | ternary, dynamic blocks, optional config | 15 min |
| 04 | [mini-module](./04-mini-module/) | module inputs/outputs, reuse, composition | 20 min |
| 05 | [rename-with-moved](./05-rename-with-moved/) | rename Terraform address safely WITHOUT losing resource (`moved` block) | 15 min |

## Practice rule
For each practical:
1. Read files and predict the plan.
2. Run fmt/init/validate/plan.
3. Change one value and predict the diff.
4. Break it intentionally (wrong type/bad value) and read the error.
5. Fix and re-validate.
