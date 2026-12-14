# Day 35 — Route 53 and ACM

| Field | Value |
|---|---|
| **Day** | 35 / 60 |
| **Level** | L3 — Cloud implementation |
| **Time** | 60–90 min |
| **Prerequisites** | Days 30, 32; **a registered domain** (or plan-only with a placeholder). |
| **Cost** | Route 53 hosted zone ~$0.50/mo + queries; ACM public certs are **free** (with ALB/CloudFront). |
| **Working dir** | `labs/04-dns` (create) / `projects/01-static-site` |

## 1. Learning objectives

By the end you can:
1. Create a Route 53 hosted zone and alias/record sets for ALB and CloudFront.
2. Request and validate an ACM certificate via DNS validation in Terraform.
3. Explain alias records vs CNAME and why ALIAS is preferred for AWS endpoints.
4. Wire HTTPS end-to-end (ACM cert → ALB/CloudFront).

## 2. Concept

### Route 53 records

| Type | Use |
|---|---|
| `A` (alias) | point apex/subdomain to ALB/CloudFront/S3 (AWS-native, no charge for alias queries to AWS targets) |
| `CNAME` | point to a hostname (cannot be used at apex) |
| `ALIAS` | Route 53 extension; use `aws_route53_record` with `alias {}` |

```hcl
data "aws_route53_zone" "main" {
  name         = var.domain_name
  private_zone = false
}

resource "aws_route53_record" "app" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "app.${var.domain_name}"
  type    = "A"

  alias {
    name                   = aws_lb.app.dns_name
    zone_id                = aws_lb.app.zone_id
    evaluate_target_health = true
  }
}
```

### ACM certificate with DNS validation

```hcl
resource "aws_acm_certificate" "cert" {
  domain_name       = var.domain_name
  validation_method = "DNS"
  subject_alternative_names = ["*.${var.domain_name}"]

  lifecycle { create_before_destroy = true }
}

resource "aws_route53_record" "cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.cert.domain_validation_options :
    dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }
  zone_id = data.aws_route53_zone.main.zone_id
  name    = each.value.name
  type    = each.value.type
  records = [each.value.record]
  ttl     = 60
}

resource "aws_acm_certificate_validation" "cert" {
  certificate_arn         = aws_acm_certificate.cert.arn
  validation_record_fqdns = [for r in aws_route53_record.cert_validation : r.fqdn]
}
```

### ACM region rule (misconception #1)

- **ALB / regional services** → certificate must be in the **same region** as the ALB.
- **CloudFront** (global) → certificate must be in **us-east-1**.
This is the single most common TLS provisioning error.

### DNS validation vs email (misconception #2)

DNS validation is fully automatable (the `for_each` over `domain_validation_options` above) and renews automatically. Email validation requires manual clicks — avoid for IaC.

### Route 53 alias vs CNAME

- ALIAS works at the **apex** (root domain) and to AWS targets cheaply.
- CNAME cannot exist at the apex and adds a lookup hop.
- For CloudFront, alias to the distribution's `domain_name` + hosted zone ID `Z2FDTNDATAQYW2`.

## 3. Hands-on build

Plan (domain required for apply):

```bash
cd labs/04-dns
terraform init -backend=false
terraform validate
terraform plan -var="domain_name=example.com"
```

**Predict:** hosted zone lookup (data), ACM cert `+1`, validation records `+N`, validation waiter `+1`, A alias record `+1`. No charge for ACM.

## 4. Real-time task

**Task:** End-to-end HTTPS for an ALB.
1. Request ACM cert (us-east-1 or ALB region).
2. Create DNS validation records; wait for `aws_acm_certificate_validation`.
3. Create an A-alias record → ALB.
4. Verify `aws acm describe-certificate ... --query 'Certificate.Status'` → `ISSUED`.
5. `curl -I https://app.<domain>` → 200 with valid TLS.

Acceptance: certificate issued, DNS resolves to the ALB, HTTPS works.

## 5. Mini-project

CloudFront + S3 with a custom domain:
- ACM cert in **us-east-1** with DNS validation.
- CloudFront distribution with `aliases = ["www.<domain>"]` and `viewer_certificate { acm_certificate_arn = ... }`.
- Route 53 A-alias (hosted zone `Z2FDTNDATAQYW2`) → distribution.

Deliverable: `https://www.<domain>` serves the private S3 origin (see `projects/01-static-site`).

## 6. Break/fix lab

**Fault:** create the ACM certificate in `us-west-2` and reference it from a CloudFront distribution.

**Symptom:** `InvalidViewerCertificate` / CloudFront requires a cert in `us-east-1`.

**Diagnosis:** `aws acm list-certificates --region us-west-2` shows it there; CloudFront needs us-east-1.

**Root cause:** CloudFront only accepts ACM certs from `us-east-1`.

**Fix:** request a cert in `us-east-1` (alias provider) and reference that ARN.

## 7. Plan reasoning

Predict: ACM cert create → validation records created → validation waiter blocks until `ISSUED` → alias record create. Changing the domain name replaces the cert (`-/+`, with `create_before_destroy`). Changing an alias target is in-place. Write and verify on a scratch zone.

## 8. Production notes

- **ACM in the right region** (ALB = region, CloudFront = us-east-1).
- **DNS validation** for automated, auto-renewing certs.
- **Alias records** for AWS targets/apex; avoid CNAME at apex.
- **`create_before_destroy`** on certs to avoid TLS gaps during replacement.
- **Cost**: hosted zone ~$0.50/mo; ACM free with integrated services.

## 9. Interview practice (answer aloud)

1. **Q:** Why must a CloudFront ACM cert be in us-east-1?
   **A:** CloudFront is a global service and only reads ACM certificates from us-east-1.
2. **Q:** DNS vs email validation?
   **A:** DNS is automatable and auto-renewing; email is manual and error-prone for IaC.
3. **Q:** ALIAS vs CNAME?
   **A:** ALIAS works at the apex and to AWS targets with no extra lookup; CNAME can't be at the apex.
4. **Q:** How do you automate ACM validation in Terraform?
   **A:** `for_each` over `domain_validation_options` creating Route 53 records, then `aws_acm_certificate_validation`.
5. **Q (scenario):** HTTPS returns a certificate mismatch after moving the app to a new ALB. Cause?
   **A:** DNS still points to the old ALB or the cert ARN wasn't updated; verify the alias target and listener certificate.

## 10. Exit criteria & self-assessment

- [ ] Created a hosted zone/records (or planned).
- [ ] Requested + DNS-validated an ACM cert.
- [ ] Wired HTTPS to ALB/CloudFront.
- [ ] Explained the ACM region rule.

Score: understanding __ / build __ / validation __ / troubleshooting __ / explanation __ = __/10

## Related

- Prev: [Day 34](./day-34-lambda.md) · Next: [Day 36 — ECR](./day-36-ecr.md)
- Reference: [`../projects/01-static-site/`](../projects/01-static-site/)
