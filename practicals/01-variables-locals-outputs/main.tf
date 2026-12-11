terraform {
  required_version = ">= 1.6.0, < 2.0.0"
}

variable "project" {
  type        = string
  description = "Project name used in naming."
  default     = "demo"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.project))
    error_message = "project must start with a lowercase letter and contain only a-z, 0-9, hyphen (2-21 chars)."
  }
}

variable "environment" {
  type        = string
  description = "Environment name."
  default     = "dev"
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod."
  }
}

variable "owner" {
  type        = string
  description = "Owner tag value."
  default     = "platform-team"
}

variable "extra_tags" {
  type        = map(string)
  description = "Extra tags merged into defaults."
  default     = {}
}

locals {
  name_prefix = "${var.project}-${var.environment}"
  default_tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "Terraform"
    Owner       = var.owner
  }
  tags = merge(local.default_tags, var.extra_tags)
}

resource "terraform_data" "example" {
  input = {
    name = local.name_prefix
    tags = local.tags
  }
}

output "name_prefix" {
  description = "Computed name prefix."
  value       = local.name_prefix
}

output "tags" {
  description = "Final merged tags."
  value       = local.tags
}

output "resource_id" {
  description = "ID of the terraform_data resource."
  value       = terraform_data.example.id
}
