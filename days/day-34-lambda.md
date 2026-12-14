# Day 34 — Lambda

| Field | Value |
|---|---|
| **Day** | 34 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 25–33; AWS sandbox. |
| **Cost** | Lambda bills per request + GB-second; usually pennies for a lab. CloudWatch Logs storage is optional cost. |
| **Working dir** | `labs/04-lambda` (create) |

## 1. Learning objectives

By the end you can:
1. Package and deploy a Lambda function with an IAM role and log group.
2. Control the function code lifecycle with `source_code_hash` to avoid missed updates.
3. Wire triggers (API Gateway, S3, EventBridge, SQS) at a high level.
4. Configure env vars, timeouts, memory, and VPC access correctly.

## 2. Concept

### Minimal Lambda in Terraform

```hcl
data "archive_file" "fn" {
  type        = "zip"
  source_file = "${path.module}/src/handler.py"
  output_path = "${path.module}/fn.zip"
}

resource "aws_lambda_function" "fn" {
  function_name    = "app-fn"
  role             = aws_iam_role.fn.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.fn.output_path
  source_code_hash = data.archive_file.fn.output_base64sha256
  timeout          = 10
  memory_size      = 256

  environment {
    variables = { LOG_LEVEL = "INFO" }
  }
}

resource "aws_cloudwatch_log_group" "fn" {
  name              = "/aws/lambda/app-fn"
  retention_in_days = 14
}
```

### `source_code_hash` is mandatory (misconception #1)

Without `source_code_hash`, Terraform won't detect code changes and will leave the deployed code stale. Always set it from the archive/file hash so `plan` shows a code update when the zip changes.

### IAM role for Lambda

```hcl
data "aws_iam_policy_document" "assume" {
  statement {
    effect    = "Allow"
    actions   = ["sts:AssumeRole"]
    principals { type = "Service"; identifiers = ["lambda.amazonaws.com"] }
  }
}

resource "aws_iam_role" "fn" {
  name               = "app-fn-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "basic" {
  role       = aws_iam_role.fn.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}
```

`AWSLambdaBasicExecutionRole` grants CloudWatch Logs write. Attach **only** additional least-privilege policies the function needs (Day 28).

### VPC access (misconception #2)

If the Lambda needs private resources (RDS), set `vpc_config` with private subnets + SG. But VPC Lambdas need a NAT/endpoints for internet and can suffer cold-start ENI overhead. Only put it in a VPC when it must reach private resources.

```hcl
vpc_config {
  subnet_ids         = module.vpc.private_subnets
  security_group_ids = [aws_security_group.fn.id]
}
```

### Triggers

| Trigger | Resource |
|---|---|
| HTTP | `aws_apigatewayv2_api` + integration + `aws_lambda_permission` |
| S3 | `aws_lambda_permission` + bucket notification config |
| Schedule | `aws_cloudwatch_event_rule` + target |
| Queue | `aws_lambda_event_source_mapping` (SQS/Kinesis/DynamoDB Streams) |

### Common misconceptions

- **"Updating handler.py redeploys automatically."** Only with `source_code_hash`; otherwise no diff.
- **"Lambda in a VPC gets internet by default."** No — it needs NAT or endpoints.
- **"More memory = more cost, no benefit."** More memory also gives more CPU; right-size with Lambda Power Tuning.

## 3. Hands-on build

Create `labs/04-lambda/src/handler.py`:

```python
import json
import os

def lambda_handler(event, context):
    return {
        "statusCode": 200,
        "body": json.dumps({"ok": True, "log_level": os.environ.get("LOG_LEVEL", "INFO")}),
    }
```

```bash
cd labs/04-lambda
terraform init -backend=false
terraform validate
terraform plan
```

**Predict:** archive `+1` (data), function `+1`, log group `+1`, role + policy attachment. Cost negligible.

## 4. Real-time task

**Task:** Invoke and update.
1. Apply.
2. `aws lambda invoke --function-name app-fn --payload '{}' out.json; Get-Content out.json`.
3. Change the handler's body and `terraform plan` → **must** show a function code update (proves `source_code_hash` works).
4. Apply and re-invoke to see the change.

Acceptance: plan detects the code change; invocation returns updated output.

## 5. Mini-project

Add an HTTP trigger with API Gateway HTTP API (v2):
- `aws_apigatewayv2_api`, integration (AWS_PROXY), route `GET /hello`, stage.
- `aws_lambda_permission` for `apigateway.amazonaws.com`.
- Test with `curl https://<api-id>.execute-api.<region>.amazonaws.com/hello`.

Deliverable: working HTTP endpoint, then destroy (API Gateway has minimal/no charge for HTTP APIs at low volume).

## 6. Break/fix lab

**Fault:** remove `source_code_hash` and change the code.

**Symptom:** `plan` shows **no changes**; deployed function stays on old code.

**Diagnosis:** compare plan to a real code edit; grep for `source_code_hash`.

**Root cause:** Terraform can't detect code drift without a hash.

**Fix:** restore `source_code_hash = data.archive_file.fn.output_base64sha256`; plan now shows the update.

## 7. Plan reasoning

Predict: editing handler.py with `source_code_hash` → `~` function code update. Changing `runtime` or `handler` → in-place update (redeploy). Changing `vpc_config` → often replacement (`-/+`). Changing `memory_size`/`timeout` → in-place. Write and verify the code-change case.

## 8. Production notes

- **Least-privilege role**; don't attach broad managed policies.
- **Log retention** — set `retention_in_days`; default is never-expire (cost/noise).
- **Concurrency/reserved concurrency** for noisy-neighbor protection.
- **VPC only when needed**; otherwise rely on endpoints.
- **Secrets**: use Secrets Manager/SSM, not env var plaintext (env vars are visible to anyone with `GetFunctionConfiguration`).

## 9. Interview practice (answer aloud)

1. **Q:** Why `source_code_hash`?
   **A:** It lets Terraform detect code changes and redeploy; without it, code updates are invisible to plan/apply.
2. **Q:** When does a Lambda need a VPC?
   **A:** When it must reach private resources (RDS, internal services); then ensure egress via NAT/endpoints for internet.
3. **Q:** How do you trigger a Lambda on S3 upload?
   **A:** Bucket notification configuration to the function + `aws_lambda_permission` allowing S3 to invoke it.
4. **Q:** How do you pass configuration safely?
   **A:** Env vars for non-secrets; Secrets Manager/SSM for secrets; least-privilege role scoped to specific secrets.
5. **Q (scenario):** Lambda times out reaching RDS after moving into a VPC. Cause?
   **A:** Subnets/SG/NAT or the DB SG not allowing the Lambda SG; check routing and both SGs (stateless not relevant here, but port must be open).

## 10. Exit criteria & self-assessment

- [ ] Deployed a Lambda with role + log group.
- [ ] Used `source_code_hash` correctly.
- [ ] Invoked it and observed a code update.
- [ ] Explained VPC/secret/IAM considerations.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 33](./day-33-rds.md) · Next: [Day 35 — Route 53 and ACM](./day-35-route53-and-acm.md)
