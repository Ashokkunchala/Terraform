# Practical 04 — Mini Module (Composition)

## Goal
Learn how to call a reusable module and pass inputs / read outputs.

## Run
```bash
terraform init -backend=false
terraform fmt -recursive
terraform validate
terraform plan
terraform apply -auto-approve
terraform output
terraform destroy -auto-approve
```

## Try
1. Add a 3rd module block calling `./modules/greeter` with a different name.
2. Add a new variable to the module (e.g. `suffix`) and wire it through.
3. Break it: remove required `name` and read the error.

## Real-world mapping
- Root module = composition (env/stack).
- Child modules = reusable components (vpc, iam, ecs-service).
- Rule: small modules, clear inputs/outputs, versioned.
