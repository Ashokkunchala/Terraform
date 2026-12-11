terraform {
  required_version = ">= 1.6.0, < 2.0.0"
}

variable "name" {
  type        = string
  description = "Name to greet."
  validation {
    condition     = length(trimspace(var.name)) > 0
    error_message = "name must not be empty."
  }
}

variable "prefix" {
  type        = string
  description = "Greeting prefix."
  default     = "Hello"
}

locals {
  message = "${var.prefix}, ${var.name}!"
}

output "message" {
  description = "Rendered greeting."
  value       = local.message
}
