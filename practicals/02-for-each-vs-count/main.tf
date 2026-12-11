terraform {
  required_version = ">= 1.6.0, < 2.0.0"
}

# --- COUNT example (index-based) ---
variable "count_names" {
  type        = list(string)
  description = "Names for count-based resources."
  default     = ["alpha", "beta", "gamma"]
}

resource "terraform_data" "by_count" {
  count = length(var.count_names)
  input = {
    index = count.index
    name  = var.count_names[count.index]
  }
}

# --- FOR_EACH example (stable key-based) ---
variable "services" {
  type = map(object({
    port    = number
    enabled = bool
  }))
  description = "Services keyed by stable name."
  default = {
    api   = { port = 8080, enabled = true }
    web   = { port = 80, enabled = true }
    admin = { port = 9000, enabled = false }
  }
}

resource "terraform_data" "by_for_each" {
  for_each = { for k, v in var.services : k => v if v.enabled }
  input = {
    service = each.key
    port    = each.value.port
  }
}

output "count_addresses" {
  description = "Count-based addresses (index-based)."
  value       = [for r in terraform_data.by_count : r.id]
}

output "for_each_keys" {
  description = "For-each keys (stable)."
  value       = keys(terraform_data.by_for_each)
}
