terraform {
  required_version = ">= 1.6.0, < 2.0.0"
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

variable "enable_monitoring" {
  type        = bool
  description = "Whether monitoring is enabled."
  default     = false
}

variable "instances" {
  type = map(object({
    size = string
    zone = string
  }))
  description = "Instance definitions."
  default = {
    web-1 = { size = "small", zone = "a" }
    web-2 = { size = "small", zone = "b" }
  }
}

locals {
  # Conditional (ternary)
  instance_count_target = var.environment == "prod" ? 3 : 1
  log_retention_days    = var.environment == "prod" ? 90 : 14

  # Conditional resource-style flag
  monitoring_tag = var.enable_monitoring ? { Monitoring = "enabled" } : {}

  # for expression: transform map to list
  instance_names = [for name, cfg in var.instances : "${name}-${cfg.zone}"]

  # for expression: filter
  small_instances = { for name, cfg in var.instances : name => cfg if cfg.size == "small" }

  # merge tags
  tags = merge(
    {
      Environment = var.environment
      ManagedBy   = "Terraform"
    },
    local.monitoring_tag
  )
}

resource "terraform_data" "config" {
  input = {
    env             = var.environment
    target_count    = local.instance_count_target
    retention_days  = local.log_retention_days
    instance_names  = local.instance_names
    small_instances = keys(local.small_instances)
    tags            = local.tags
  }
}

output "target_count" {
  value       = local.instance_count_target
  description = "Desired count based on environment."
}

output "instance_names" {
  value       = local.instance_names
  description = "Computed instance names."
}

output "tags" {
  value       = local.tags
  description = "Final tags (conditional merge)."
}
