# Day 36 — ECR (Elastic Container Registry)

| Field | Value |
|---|---|
| **Day** | 36 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–35; AWS sandbox; Docker installed (optional for push). |
| **Cost** | ECR storage ~$0.10/GB-month; negligible for a lab. Scanning adds small cost. |
| **Working dir** | `projects/03-eks-platform` (`main.tf` ECR), `projects/02-ecs-platform` |

## 1. Learning objectives

By the end you can:
1. Create an ECR repository with immutable tags, scan-on-push, and encryption.
2. Add a lifecycle policy to expire old images (cost control).
3. Authenticate Docker and push/pull images (with `docker login` via `aws ecr get-login-password`).
4. Explain cross-account/cross-region ECR access and repository policies.

## 2. Concept

### ECR repository (hardened)

```hcl
resource "aws_ecr_repository" "app" {
  name                 = "app"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration { scan_on_push = true }

  encryption_configuration { encryption_type = "AES256" }

  tags = { Project = "app", ManagedBy = "Terraform" }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep latest 20 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}
```

The repo's `projects/03-eks-platform/main.tf` already implements exactly this (IMMUTABLE + scan-on-push + AES256 + lifecycle keep-20).

### Why IMMUTABLE tags (misconception #1)

`image_tag_mutability = "IMMUTABLE"` prevents overwriting an existing tag (e.g., re-pushing `latest`). This guarantees that a tag maps to exactly one image digest — critical for reproducible deploys and rollbacks. Use `MUTABLE` only for throwaway dev tags.

### Push/pull

```bash
AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
AWS_REGION=us-east-1
REPO="$AWS_ACCOUNT.dkr.ecr.$AWS_REGION.amazonaws.com/app"

aws ecr get-login-password --region $AWS_REGION \
  | docker login --username AWS --password-stdin "$AWS_ACCOUNT.dkr.ecr.$AWS_REGION.amazonaws.com"

docker build -t "$REPO:1.0.0" .
docker push "$REPO:1.0.0"
```

### Authentication model

- **Same account/role**: IAM policy (`ecr:GetAuthorizationToken`, `ecr:*` scoped) is enough — no repo policy.
- **Cross-account**: both the caller IAM policy **and** the repository policy (`aws_ecr_repository_policy`) must allow access.
- **EKS/ECS pull**: task/node role needs `ecr:GetAuthorizationToken`, `ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer`.

### Common misconceptions

- **"`latest` is a reliable version."** No — it's mutable/ambiguous. Tag with immutable versions or deploy by digest.
- **"Scan-on-push scans the whole image deeply."** It does basic CVE scanning (enhanced scanning is a separate paid feature).
- **"Pushing is free."** Storage bills monthly per GB; lifecycle policies control it.

## 3. Hands-on build

Read the ECR block in `projects/03-eks-platform/main.tf`. Plan it (or a standalone `labs/04-ecr`):

```bash
cd labs/04-ecr
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** repository `+1`, lifecycle policy `+1`. No charge until an image is pushed.

Optional push (sandbox):
```bash
REPO=$(terraform output -raw repository_url)
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin "${REPO%%/*}"
docker build -t "$REPO:1.0.0" .
docker push "$REPO:1.0.0"
aws ecr describe-images --repository-name app --query 'imageDetails[*].[imageTags]'
```

## 4. Real-time task

**Task:** Prove immutability and lifecycle.
1. Push image tag `1.0.0`, then attempt to re-push a different image to `1.0.0`.
2. Observe `ImageTagAlreadyExistsException` (immutability enforced).
3. Push 25 tags; confirm the lifecycle policy begins expiring beyond 20 (may take up to 24h).

Acceptance: re-push to an existing tag fails; lifecycle policy exists and is valid (`aws ecr get-lifecycle-policy`).

## 5. Mini-project

Wire ECR into the ECS project (`projects/02-ecs-platform`) or EKS project:
- Ensure the task/node role can pull (least privilege).
- Build/push an image via the provided `scripts/push-image.sh` (ECS) or `deploy.sh` (EKS).
- Deploy a task/pod that uses `image = "<repo>:1.0.0"`.

Deliverable: running container pulled from your ECR repo.

## 6. Break/fix lab

**Fault:** ECS task fails to pull with `CannotPullContainerError`.

**Symptom:** task stops; events show image pull failure/`AccessDenied` or `ImageNotFound`.

**Diagnosis:** check the task execution role for ECR permissions, image tag exists (`describe-images`), region/account in the image URL, and NAT/endpoints for private subnets.

**Root cause:** missing ECR permissions or wrong image reference/no egress.

**Fix:** add `ecr:GetAuthorizationToken`/`BatchGetImage`/`GetDownloadUrlForLayer` to the execution role; fix image URL; ensure egress (NAT or ECR endpoints).

## 7. Plan reasoning

Predict: repo `+1`, lifecycle `+1`, empty until push. Changing `image_tag_mutability` to IMMUTABLE is in-place (affects future pushes). Adding a repo policy is `+1`. Changing repo name forces replacement (`-/+`) and loses images — treat as a migration.

## 8. Production notes

- **IMMUTABLE tags + scan-on-push + lifecycle** — the production default.
- **Pull by digest** in deployments for exact reproducibility.
- **Least-privilege pull** role; no broad `ecr:*`.
- **Cross-account** needs a repo policy in addition to IAM.
- **Cost**: storage + scanning; lifecycle keeps it bounded.

## 9. Interview practice (answer aloud)

1. **Q:** Why use immutable image tags?
   **A:** A tag maps to one digest, so deploys/rollbacks are reproducible and `latest`-style ambiguity is eliminated.
2. **Q:** How does an ECS task authenticate to ECR?
   **A:** The task execution role provides `ecr:GetAuthorizationToken`/pull permissions; the agent pulls on task start.
3. **Q:** What does scan-on-push do?
   **A:** Basic CVE scanning of the image layer manifest on push; enhanced scanning is a separate feature.
4. **Q:** How do you control ECR cost?
   **A:** A lifecycle policy expiring old images plus immutable tags to avoid junk tags.
5. **Q (scenario):** Cross-account EKS can't pull from your ECR. Fix?
   **A:** Add an ECR repository policy granting the other account/node role pull, and ensure that role also has ECR IAM permissions.

## 10. Exit criteria & self-assessment

- [ ] Created a hardened ECR repo with lifecycle.
- [ ] Pushed/pulled an image (or documented the flow).
- [ ] Explained immutability and pull permissions.
- [ ] Diagnosed a pull failure.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 35](./day-35-route53-and-acm.md) · Next: [Day 37 — ECS/Fargate](./day-37-ecs-fargate.md)
- Reference: [`../projects/03-eks-platform/main.tf`](../projects/03-eks-platform/main.tf)
