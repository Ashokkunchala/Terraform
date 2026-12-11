# Practical 01 — Variables, Locals, Outputs

## Goal
Understand inputs (variables), internal computed values (locals), and exported values (outputs).

## Run
```bash
terraform init -backend=false
terraform fmt -recursive
terraform validate
terraform plan -var='project=myapp' -var='environment=dev' -var='owner=ashok'
terraform apply -auto-approve -var='project=myapp' -var='environment=dev'
terraform output
terraform destroy -auto-approve
```

## Try (predict first)
1. Change `environment` to `prod` — what changes?
2. Add `-var='extra_tags={CostCenter="123"}'` — see merged tags.
3. Break it: set `environment=qa` — read validation error.
4. Break it: set `project="Bad_Name"` — read regex validation error.

## Key takeaways
- Variables = API of your config. Always type + describe + validate.
- Locals = DRY computed values.
- Outputs = stable values for humans/modules/CI.
