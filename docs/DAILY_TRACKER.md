# Daily Learning Tracker (Terraform Basics to Advanced)

Use this daily. Copy the "Today's log" block into `logs/study-log.md` (or keep your own private log). Update `progress.json`/`PROGRESS.md` with the tracker script.

## Daily routine (60-90 min)
| Time | Activity | Output |
|---|---|---|
| 5 min | Recall yesterday (no notes) | 3 sentences |
| 10-15 min | Read today's lesson (`days/day-XX-*.md`) + notes | 3 key ideas |
| 20-30 min | Hands-on practical/lab | code + commands run |
| 5-10 min | Predict plan, then run fmt/init/validate/plan/test | plan reasoning |
| 10 min | Break/fix: introduce 1 safe error, diagnose, fix | symptom + root cause |
| 5-10 min | 5 interview Qs (aloud) | answers |
| 5 min | Log + update progress | tracker updated |

Minimum day (30 min): Recall + one practical + validate + 3 interview Qs + log.

## Weekly review (every 7 sessions)
- Check `PROGRESS.md` / run `.\scripts\track_progress.ps1 -Action list`.
- Weakest 2 topics -> repeat next sessions.
- Confirm: can you explain + do it without notes? If not, status = `needs-review`.

## Commands (exact)
```powershell
# list progress
.\scripts\track_progress.ps1 -Action list

# start a day
.\scripts\track_progress.ps1 -Action update -Day 1 -Status in-progress -Mastery 0 -Note "read lesson, ran foundations lab"

# complete a day
.\scripts\track_progress.ps1 -Action update -Day 1 -Status completed -Mastery 4 -Note "fmt/validate/test passed; fixed validation error"

# mark for review
.\scripts\track_progress.ps1 -Action update -Day 6 -Status needs-review -Mastery 2 -Note "confused count vs for_each"

# render dashboard
.\scripts\track_progress.ps1 -Action render
```

## Mastery scale (0-5)
- 0 = not started
- 1 = read only
- 2 = followed steps with help
- 3 = did it, needed notes
- 4 = can do + explain + troubleshoot small error
- 5 = can teach it, handle real-world scenario

## Today's log (copy/paste template)
```markdown
## Date: YYYY-MM-DD
- Day/Topic: Day __ — ____________
- Time spent: __ min
- Goal:
- What I learned (3 bullets):
  - 
  - 
  - 
- Hands-on (commands run):
  - `terraform fmt -recursive` (result)
  - `terraform init -backend=false` (result)
  - `terraform validate` (result)
  - `terraform plan` (result/summary)
  - `terraform test` (if applicable)
- Plan reasoning (before apply): what will be created/changed/replaced/destroyed?
- Break/fix drill:
  - Fault injected:
  - Symptom/error:
  - Root cause:
  - Fix:
- Real-world scenario practiced: (from docs/REAL_WORLD_SCENARIOS.md) #
- Interview questions practiced (5):
  1. Q:  A:
  2. Q:  A:
  3. Q:  A:
  4. Q:  A:
  5. Q:  A:
- Mastery score (0-5):
- Blockers / questions:
- Next action:
- Cleanup done (destroy/verified no billable resources): yes/no/n/a
```

## 12-week suggested schedule (flexible, mastery-based)
| Week | Focus | Days/Materials |
|---|---|---|
| 1 | Foundations + HCL | Days 1-7, labs/00-local-basics, practicals 01-02 |
| 2 | Types/expressions/loops/meta-args | Days 8-15, practicals 02-04 |
| 3 | State | Days 16-19, state scenarios |
| 4 | Modules + refactor/import | Days 20-24, modules/naming, modules/tags |
| 5 | AWS networking/IAM | Days 25-28, labs/01 |
| 6 | AWS compute/LB/ASG | Days 29-31, projects |
| 7 | AWS data/serverless/containers | Days 32-38 |
| 8 | EKS + CI/CD + testing | Days 39-43 |
| 9 | Security/policy/cost/ops | Days 44-48 |
| 10 | Scale/org/DR | Days 49-57 |
| 11 | Capstones | Days 58-60, projects 01-03 |
| 12 | Interview bootcamp + weak areas | interview bank + scenarios, repeat weak days |

Adjust pace: if mastery < 3, repeat; if >= 4, move on.
