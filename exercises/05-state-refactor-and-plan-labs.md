# Exercise 05 — State, Refactor and Plan-Review Labs

These are the tasks an interviewer actually hands you at a terminal: rename without losing the object, move it into a module, convert `count` to `for_each`, import something that already exists, prove drift, and read a plan before you apply it.

Every lab here is **cloud-free**. It uses `terraform_data`, `random_id` and `local_file`, so it costs nothing, needs no credentials, and runs in a scratch directory. Run each lab in its own directory, because state is per-directory and that is the point of several of them.

```bash
terraform version   # these labs assume >= 1.9 (moved 1.1+, import blocks 1.5+)
```

Scoring, same rubric as [Exercise 04](./04-multi-cloud-design.md): 0–2 on technical accuracy, evidence from the plan, trade-offs, safety, and recovery. Do not move on below 8/10, and never run a lab against a real environment until you can predict the plan line before you see it.

Answer pattern for every lab, said out loud: **Situation → Risk → What I check → Safe fix → How I prevent it.**

---

## Lab 1 — Rename a resource without losing it (`moved`)

**Task:** the resource address changes, the real object must not be recreated.

```hcl
# versions.tf
terraform {
  required_version = ">= 1.9.0, < 2.0.0"
  required_providers {
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
}
```

```hcl
# step 1: baseline — main.tf
resource "random_id" "old_name" {
  byte_length = 4
}
```

```bash
terraform init
terraform apply -auto-approve
terraform state list                 # random_id.old_name
terraform state show random_id.old_name | grep '^ *id'   # note the id, you will check it again
```

Now rename it. Change the block label **and** add the `moved` block in the same change:

```hcl
# step 2: renamed — main.tf
moved {
  from = random_id.old_name
  to   = random_id.suffix
}

resource "random_id" "suffix" {
  byte_length = 4
}
```

```bash
terraform plan
# expected: "random_id.old_name has moved to random_id.suffix"
# and NOTHING else. No "must be replaced", no "will be destroyed".
terraform apply
terraform state show random_id.suffix | grep '^ *id'    # same id as before
```

**Break it on purpose.** Remove the `moved` block, run `terraform plan` again. You will see `-/+` on `random_id.suffix`: a destroy and a create. Put the block back. That is the whole lesson, and it takes ten seconds to prove.

**What the interviewer is listening for:** you check the plan for a move line before you apply, you keep the `moved` block in the code until every environment has applied it, and you know that removing it too early breaks anyone who has not.

**Prevention:** for anything stateful, `lifecycle { prevent_destroy = true }` on the resource. Then a mistaken recreate fails loudly instead of deleting data.

---

## Lab 2 — Move a resource into a module

**Task:** extract a resource into a child module without recreating it. This is the refactor that actually happens on real teams.

```hcl
# step 1: before — main.tf
resource "random_id" "app" {
  byte_length = 4
}
```

```hcl
# step 2: after — modules/suffix/main.tf
resource "random_id" "this" {
  byte_length = var.byte_length
}

variable "byte_length" {
  type    = number
  default = 4
}

output "hex" {
  value = random_id.this.hex
}
```

```hcl
# step 2: after — root main.tf
module "suffix" {
  source = "./modules/suffix"
}

moved {
  from = random_id.app
  to   = module.suffix.random_id.this
}
```

```bash
terraform init      # required after adding a module
terraform plan      # "has moved to module.suffix.random_id.this"
terraform apply
terraform output    # module output resolves, id unchanged
```

**Watch out:** `terraform init` must run before `plan`, or the module address is unknown and the move looks wrong. If the plan shows a destroy and create, the `to` address is wrong — read it as `module.<name>.<resource_type>.<name>`, in that order.

---

## Lab 3 — Convert `count` to `for_each` without touching the objects

**Task:** `count` is index-keyed, so removing an item from the middle shifts every index after it and recreates resources. Convert to `for_each` and keep the objects.

```hcl
# step 1: before — main.tf
variable "envs" {
  default = ["dev", "stage", "prod"]
}

resource "random_id" "env" {
  count       = length(var.envs)
  byte_length = 3
  keepers     = { env = var.envs[count.index] }
}
```

```bash
terraform init && terraform apply -auto-approve
terraform state list      # random_id.env[0] [1] [2]
```

```hcl
# step 2: after — main.tf
variable "envs" {
  default = ["dev", "stage", "prod"]
}

resource "random_id" "env" {
  for_each    = toset(var.envs)
  byte_length = 3
  keepers     = { env = each.key }
}

moved { from = random_id.env[0] to = random_id.env["dev"] }
moved { from = random_id.env[1] to = random_id.env["stage"] }
moved { from = random_id.env[2] to = random_id.env["prod"] }
```

```bash
terraform plan    # three move lines, no destroy, no create
terraform apply
terraform state list   # random_id.env["dev"] ...
```

**Then prove why it was worth it.** From the `for_each` version, remove `"stage"` from the list and plan: exactly one destroy, nothing else touched. From the `count` version, remove `"stage"` and plan: `[1]` and `[2]` shift, so you get a destroy and two replacements. Say that difference out loud; it is the answer to "why `for_each`".

**Interview line:** "`count` keys by position, `for_each` keys by name. Position is not stable under edit, so `count` turns an ordinary deletion into a chain of recreations."

---

## Lab 4 — Import something that already exists

**Task:** an object exists but is not in state. Bring it under management without recreating it.

```hcl
# versions.tf — add the local provider
terraform {
  required_version = ">= 1.9.0, < 2.0.0"
  required_providers {
    local = { source = "hashicorp/local", version = "~> 2.5" }
  }
}
```

Create the file by hand, as if someone had made it in the console:

```bash
mkdir -p lab04 && cd lab04
echo "created by hand, not by terraform" > hello.txt
```

```hcl
# main.tf — declarative import (Terraform 1.5+)
import {
  to = local_file.greeting
  id = "${path.module}/hello.txt"
}

resource "local_file" "greeting" {
  filename = "${path.module}/hello.txt"
  content  = "created by hand, not by terraform"
}
```

```bash
terraform init
terraform plan      # "1 to import, 0 to add, 0 to change, 0 to destroy"
terraform apply
terraform state list
```

**Alternative, the older way:** delete the `import` block, then

```bash
terraform import local_file.greeting ./hello.txt
```

The difference matters in an interview: `terraform import` changes state only and writes nothing to the code, so the next person has no record of how the object got there. An `import` block is in version control, it can be reviewed, and it can be replayed in another environment.

**Generating the config instead of writing it:** with the object imported and no resource block, run

```bash
terraform plan -generate-config-out=generated.tf
```

Then read `generated.tf` critically. It is a starting point, not a finished resource: it includes computed attributes you would not write yourself, and it needs trimming before it goes into a real configuration.

**If the plan after import shows changes:** that is expected and it is the useful signal — the code does not yet describe the object as it is. Fix the code until the plan is empty, rather than applying and letting Terraform "correct" a live object.

---

## Lab 5 — State surgery, and when not to do it

**Task:** move an address inside state by hand, and understand why this is the last resort.

```bash
terraform state list
terraform state show random_id.env["dev"]
```

```bash
# move an address inside the same state
terraform state mv 'random_id.env["dev"]' 'random_id.env["development"]'

# remove an object from management WITHOUT destroying it
terraform state rm 'random_id.env["development"]'

# take a copy of state before anything manual
terraform state pull > backup-$(date +%Y%m%d-%H%M%S).tfstate
```

Rules that keep this safe:

- **Back up first** with `state pull`, every time. State in an S3 backend has versioning, which is the real safety net; a local state file has nothing.
- **Lock awareness:** if the backend uses DynamoDB locking, a manual operation while a pipeline is applying is how state gets corrupted. Check for a lock first.
- **Prefer `moved` blocks** for anything a `moved` block can express. A `moved` block is in the code, reviewable, and reproducible in the next environment; `state mv` is a story someone tells you later.
- **`state mv` across state files** is the one case a `moved` block cannot cover: `terraform state mv -state=old.tfstate -state-out=new.tfstate 'resource.a' 'resource.a'`. Write the reason in the pull request, because there is no other audit trail.
- **Never `state rm` to "fix" a plan you do not understand.** It hides the object from Terraform and leaves it running, unmanaged, still costing money.

---

## Lab 6 — Drift detection with a refresh-only plan

**Task:** something changed outside Terraform. Detect it, then decide whether to accept it or revert it.

```bash
cd lab04        # the local_file lab
terraform apply
cat hello.txt
```

Now change the file outside Terraform, the way a person would on a server:

```bash
echo "changed by hand at 3am" > hello.txt
```

```bash
terraform plan
# shows: local_file.greeting will be updated in-place (content: "created by hand..." -> "changed by hand...")

terraform plan -refresh-only
# shows only the drift, with no proposal to change anything:
# "Note: Objects have changed outside of Terraform"

terraform apply -refresh-only
# accepts reality into state; now plan is clean but the file is still the hand-edited one
```

The decision that matters: **refresh-only accepts the drift**, so state now records what is really there. A normal `apply` **reverts the drift**, putting the declared content back. Both are valid; choosing without looking is not.

**In a real environment:** drift is a process problem before it is a Terraform problem. If a console change was correct, codify it; if it was not, apply and put it back; then remove console write access in production so the pipeline is the only path.

---

## Lab 7 — Plan review discipline (the gate, not the ceremony)

**Task:** make the plan something a reviewer can actually judge, and make CI fail on the wrong thing.

```bash
terraform plan -out=tfplan
terraform show -json tfplan > plan.json
```

Find anything that destroys or replaces:

```bash
jq -r '.resource_changes[]
       | select(.change.actions | index("delete"))
       | "\(.address)  \(.change.actions | join("+"))"' plan.json
```

`["delete","create"]` is a replacement. `["delete"]` is a destroy. On a data-bearing resource either one stops the apply until someone has explained it.

Gate a pipeline on "did anything change at all":

```bash
terraform plan -detailed-exitcode
# 0 = no changes, 1 = error, 2 = changes present
```

Rules for the review itself:

- **One concern per change.** A rename plus a feature is unreviewable, because the plan has twenty lines and the one that matters is invisible.
- **`-target` is for recovery, not for delivery.** A targeted apply leaves state partly updated and the next full plan is unpredictable. If you used `-target` during an incident, run a full plan immediately afterwards and reconcile.
- **`prevent_destroy` on the resources that would end the company.** It is not a backup; it is a stop sign that makes a wrong plan fail instead of succeed.
- **The saved plan file is the thing you apply**, not a fresh plan at apply time. Between the review and the apply, the world can change.

---

## Lab 8 — State lock incident

**Task:** an apply is stuck on a lock and someone wants to `force-unlock`.

```bash
# the error looks like:
# Error: Error acquiring the state lock
# Lock Info: ID: 1699...  Operation: OperationTypeApply  Who: ci-runner@...
```

Sequence, in order:

1. Find out whether the apply is **actually still running**. Check the pipeline, the runner, and the backend lock table. A lock held by a running apply must never be forced.
2. If the process is genuinely dead, `terraform force-unlock <LOCK_ID>` with the exact ID from the error.
3. Plan immediately. If the interrupted apply half-finished, the plan tells you what is inconsistent, and that is the real incident.
4. Prevent it: a CI job that cannot be cancelled mid-apply, and a lock table that is monitored.

**Interview line:** "`force-unlock` does not fix anything, it removes the protection. You unlock only after you have proven the holder is dead, and then you plan before you touch anything else."

---

## Cleanup

```bash
terraform destroy -auto-approve     # in each lab directory
```

Nothing in these labs creates a cloud resource, so a missed `destroy` costs nothing except a stale state file. Delete the directories when you are done, because a stale `.terraform` directory with a different provider set is its own small mystery later.

---

## Rapid-fire answers these labs earn you

- **Rename a resource:** `moved` block, plan must say "has moved to", keep it until every environment has applied.
- **Forgot the `moved` block:** destroy and create. Fine for stateless, data loss for stateful.
- **`moved` limits:** it works inside one state only, and `from`/`to` are static addresses — so `count` to `for_each` needs one block per index.
- **Import:** an `import` block is reviewable and repeatable; `terraform import` is state-only and invisible to the next person.
- **Drift:** `plan -refresh-only` shows it without proposing a change; `apply -refresh-only` accepts it; a normal apply reverts it.
- **`count` vs `for_each`:** position versus name, and position is not stable under edit.
- **Plan review:** `-out`, `show -json`, look for `delete`, `-detailed-exitcode` in CI, one concern per change, `-target` only for recovery.
