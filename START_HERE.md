# START HERE — Terraform Learning Hub (Basics to Advanced)

This repository is your end-to-end Terraform learning system: **notes + materials + practicals + labs + projects + real-world scenarios + interview prep + daily tracking**.

## Goal
Learn Terraform from basics to advanced by doing small daily practice, building real labs, troubleshooting production-style scenarios, and tracking mastery.

## How to use this repo (daily)
1. Open the tracker: `docs/DAILY_TRACKER.md` (log your session).
2. Pick today's lesson from `days/README.md` (canonical 60-day path).
3. Read the concept notes: lesson file + `notes/README.md` topic notes.
4. Do a small practical from `practicals/` (5-20 min, no cloud needed).
5. Do the lesson lab (cloud-free first: `labs/00-local-basics`; then AWS/Azure/GCP labs).
6. Practice 1 real-world scenario from `docs/REAL_WORLD_SCENARIOS.md`.
7. Answer 5 interview questions from `docs/INTERVIEW_QUESTIONS_PERFECT_ANSWERS.md` (say answers aloud).
8. Update progress:
   ```powershell
   .\scripts\track_progress.ps1 -Action update -Day <N> -Status in-progress -Mastery <0-5> -Note "what you did"
   .\scripts\track_progress.ps1 -Action update -Day <N> -Status completed -Mastery <0-5> -Note "evidence"
   .\scripts\track_progress.ps1 -Action list
   ```
9. Commit only learning code/docs (never state, secrets, tfvars secrets, .terraform).

## Learning path (basics -> advanced)
| Stage | What to learn | Do this in repo |
|---|---|---|
| 0. Setup & safety | CLI, fmt/validate/plan/apply, .gitignore, no secrets | `labs/00-local-basics`, `DAILY_PRACTICE_LEVELS.md` |
| 1. HCL basics | resources, variables, outputs, locals, types, expressions | `days/day-01..15`, `practicals/01-03` |
| 2. State & lifecycle | state, remote backend, locking, drift, import, moved, refresh | `days/day-16..24`, `docs/REAL_WORLD_SCENARIOS.md` (state/drift) |
| 3. Modules & environments | module design, versioning, workspaces vs dirs, composition | `days/day-20..24,49,54,55`, `modules/` |
| 4. AWS real infra | VPC, SG, IAM, EC2, ALB, ASG, S3, RDS, Lambda, ECS/EKS | `labs/01-s3-static-data`, `projects/00-03` |
| 5. Multi-cloud | Azure/AWS/GCP provider/auth/state differences | `labs/02-azure-storage`, `labs/03-gcp-storage`, `MULTI_CLOUD_LEARNING_PATH.md` |
| 6. Production/DevOps | CI/CD, testing, scanning, policy, cost, DR, upgrades | `days/day-41..57`, `.github/` |
| 7. Interview/capstone | design, troubleshooting, trade-offs | `days/day-58..60`, `docs/INTERVIEW_QUESTIONS_PERFECT_ANSWERS.md` |

## The safe Terraform workflow (memorize)
```bash
terraform fmt -recursive
terraform init -backend=false   # or real backend when configured
terraform validate
terraform plan -out=tfplan      # review every change
terraform show tfplan
terraform apply tfplan          # only after review, in approved sandbox
terraform destroy               # only for disposable sandbox resources
```
Plan symbols: `+` create, `-` destroy, `~` update in-place, `-/+` replace (destroy then create), `+/-` create then destroy. **Any `-/+` or `-` on data resources = STOP and investigate.**

## Where everything is
- `days/` — daily lessons (canonical index: `days/README.md`).
- `practicals/` — small runnable local examples (no cloud). Includes `05-rename-with-moved/` for the real-time rename-without-losing-resource drill.
- `labs/` — hands-on labs (local + AWS/Azure/GCP runbooks).
- `projects/` — end-to-end AWS projects.
- `modules/` — reusable module examples.
- `docs/REAL_WORLD_SCENARIOS.md` — production scenarios + troubleshooting playbook.
- `docs/INTERVIEW_QUESTIONS_PERFECT_ANSWERS.md` — basics-to-advanced Q&A (perfect answers).
- `docs/RISK_PLAYBOOK.md` — simple-to-heavy risk playbook: tiered tasks, guards, plan-symbol safety, and interview answer frames.
- `docs/REAL_TIME_INTERVIEW_SCENARIOS.md` — many live real-time scenarios (rename without losing resource, state lock, drift, import, CI, prod DB replace, etc.).
- `docs/DAILY_TRACKER.md` — daily log/tracking template.
- `docs/STUDY_MATERIALS.md` — curated official materials/links.
- `references/` — command cheat sheet + interview banks.
- `PROGRESS.md` / `progress.json` — machine-tracked progress (use `scripts/track_progress.ps1`).

## Daily minimum (30-45 min)
- 10 min: read lesson / notes
- 15 min: run one practical or lab command sequence
- 10 min: 1 scenario + 3 interview questions
- 5 min: log progress

## Rules (non-negotiable)
- Never commit secrets, `.tfstate`, `.tfvars` with real values, `.terraform/`, plan files.
- Always review plan before apply; never auto-apply to prod.
- Use least-privilege IAM and remote state with locking/encryption for teams.
- Pin provider/module versions; upgrade deliberately.
- Destroy sandbox resources and verify cleanup to avoid cost.
