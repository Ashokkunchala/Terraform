# Day 28 — IAM

| Field | Value |
|---|---|
| **Day** | 28 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 01–27; AWS sandbox. |
| **Cost** | IAM is free. |
| **Working dir** | `projects/03-eks-platform` (`iam.tf`), `labs/04-vpc` |

## 1. Learning objectives

By the end you can:
1. Build least-privilege IAM roles, policies, and trust policies in Terraform.
2. Explain role assumption (trust policy) vs identity policy vs resource policy.
3. Avoid `"*"` actions/resources and wildcard admin bugs.
4. Design IRSA / pod identity and OIDC federation for workloads.

## 2. Concept

### The IAM building blocks

| Object | Purpose |
|---|---|
| **User** | long-lived identity (avoid for CI; prefer roles) |
| **Role** | assumed identity with a **trust policy** (who can assume it) |
| **Policy** | JSON document of Allow/Deny on Actions/Resources |
| **Trust policy** | defines principals allowed to assume the role |
| **Permission boundary** | hard cap on a role/user's max permissions |

### Least-privilege policy (scoped)

```hcl
data "aws_iam_policy_document" "read_bucket" {
  statement {
    sid       = "ReadAppBucket"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [
      aws_s3_bucket.app.arn,
      "${aws_s3_bucket.app.arn}/*",
    ]
  }
}
```

- Scope **actions** to what's needed and **resources** to specific ARNs.
- Avoid `Action: "*"` / `Resource: "*"` — flag as an exception with justification if unavoidable.

### Role trust + attachment

```hcl
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    effect    = "Allow"
    actions   = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app" {
  name               = "app-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy" "app" {
  role   = aws_iam_role.app.id
  policy = data.aws_iam_policy_document.read_bucket.json
}
```

### Three policy layers (misconception #1)

An action is allowed only if **identity policy** (or group/role) AND **resource policy** (if the resource has one, e.g., S3/KMS) AND any **permissions boundary** allow it; an explicit **Deny** anywhere wins. People often forget the resource policy on cross-account S3/KMS access.

### Workload identity: IRSA vs Pod Identity

- **IRSA** (IAM Roles for Service Accounts): annotate a Kubernetes service account with a role ARN; the OIDC provider trusts the cluster. Granular per-service-account.
- **EKS Pod Identity**: newer, simpler association (`aws_eks_pod_identity_association`) without OIDC per cluster.
The repo's `projects/03-eks-platform/iam.tf` uses **Pod Identity** for the ALB controller (`pods.eks.amazonaws.com` trust + `aws_eks_pod_identity_association`).

### CI federation: OIDC, no long-lived keys

```hcl
data "aws_iam_policy_document" "github_assume" {
  statement {
    effect    = "Allow"
    actions   = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:myorg/myrepo:ref:refs/heads/main"]
    }
  }
}
```

GitHub Actions assumes this role with a short-lived token (Day 41) — no `AKIA...` keys.

### Common misconceptions

- **"Deny in one policy is overridden by Allow in another."** No — explicit Deny always wins.
- **"Admin role is fine for CI."** No — least privilege + blast radius; scope to what the pipeline deploys.
- **"Resource policies don't matter for same-account access."** Often they do (S3, KMS); check both layers.

## 3. Hands-on build

Read `projects/03-eks-platform/iam.tf`. Note:
- trust policy for `pods.eks.amazonaws.com`,
- policy with ALB controller actions (broad `elasticloadbalancing:*`, `wafv2:*` — the documented AWS controller policy; flag as an accepted exception),
- `aws_eks_pod_identity_association`.

Build a scoped role in `labs/04-iam/` (create it):

```bash
cd labs/04-iam
terraform init -backend=false
terraform validate
terraform plan
```

```hcl
data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "assume" {
  statement {
    effect    = "Allow"
    actions   = ["sts:AssumeRole"]
    principals { type = "Service"; identifiers = ["ec2.amazonaws.com"] }
  }
}

resource "aws_iam_role" "app" {
  name               = "lab-app-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

data "aws_iam_policy_document" "perm" {
  statement {
    sid       = "ListOnlyOwnBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::lab-app-${data.aws_caller_identity.current.account_id}"]
  }
}

resource "aws_iam_role_policy" "app" {
  role   = aws_iam_role.app.id
  policy = data.aws_iam_policy_document.perm.json
}
```

**Predict:** 1 role, 1 inline policy, scoped to one bucket ARN, trust only EC2.

## 4. Real-time task

**Task:** Fix an over-permissive role.
1. Start with a role granted `s3:*` on `*`.
2. Rewrite to only `s3:GetObject`/`s3:PutObject` on your bucket ARN.
3. Use `aws iam simulate-principal-policy` to prove a forbidden action is denied.

```bash
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::<acct>:role/lab-app-role \
  --action-names s3:DeleteBucket \
  --resource-arns arn:aws:s3:::lab-app-<acct>
```

Acceptance: `EvalDecision` = `implicitDeny` for the forbidden action.

## 5. Mini-project

Build a CI OIDC role skeleton:
- `aws_iam_openid_connect_provider` for `token.actions.githubusercontent.com`,
- role trusting `repo:ORG/REPO:ref:refs/heads/main`,
- scoped policy (e.g., S3/PutObject to a deploy bucket).
Document how the pipeline uses `permissions: id-token: write` (Day 41) — no static keys.

## 6. Break/fix lab

**Fault:** trust policy principal is `ec2.amazonaws.com` but the workload is a Lambda.

**Symptom:** `AccessDenied` / `not authorized to perform: sts:AssumeRole` when Lambda assumes it.

**Diagnosis:** `aws sts get-caller-identity` on the failure; inspect the role trust policy.

**Root cause:** trust policy doesn't allow `lambda.amazonaws.com`.

**Fix:** update the trust principal (add Lambda) with least privilege; re-test.

## 7. Plan reasoning

Predict: new role = `+1`, inline policy = `+1`, trust from policy document is reflected in the role (not a separate resource). Changing a policy's actions yields an in-place `~` on `aws_iam_role_policy`. Replacing which principal can assume the role changes the role's trust policy (in-place). Write and verify.

## 8. Production notes

- **Least privilege** always; scope actions + resources; no `*`.
- **No long-lived access keys** in CI — use OIDC federation (Day 41).
- **Permissions boundaries** for delegated roles to cap blast radius.
- **Resource policies** for S3/KMS/queues; check both layers for cross-account.
- **Audit**: CloudTrail + IAM Access Analyzer; rotate/eliminate users.

## 9. Interview practice (answer aloud)

1. **Q:** Difference between a role and a user?
   **A:** A user has long-lived credentials; a role is assumed via a trust policy and issues temporary credentials — preferred for workloads/CI.
2. **Q:** What does a trust policy do?
   **A:** Defines which principals (services/accounts/federated) may assume the role.
3. **Q:** How do you give least privilege to CI?
   **A:** An OIDC-federated role scoped to the repo/branch with only the actions/resources the pipeline needs; no static keys.
4. **Q:** Can an explicit Deny be overridden?
   **A:** No — explicit Deny always wins over any Allow.
5. **Q (scenario):** Cross-account S3 read is denied though the role allows `s3:GetObject`. Why?
   **A:** The bucket policy must also grant the role access (resource-policy layer), and KMS key policy if encrypted. Allow both layers.

## 10. Exit criteria & self-assessment

- [ ] Built a role + scoped policy + trust.
- [ ] Explained the three policy layers.
- [ ] Proven a forbidden action with `simulate-principal-policy`.
- [ ] Sketched OIDC/IRSA/Pod Identity.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 27](./day-27-security-groups-and-nacls.md) · Next: [Day 29 — EC2](./day-29-ec2.md)
- Reference: [`../projects/03-eks-platform/iam.tf`](../projects/03-eks-platform/iam.tf)
