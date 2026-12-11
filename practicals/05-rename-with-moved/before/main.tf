terraform {
  required_version = ">= 1.6.0, < 2.0.0"
}

# STEP 1 (BEFORE): original name
resource "terraform_data" "app_server_old" {
  input = {
    name = "web-server-01"
    role = "frontend"
  }
}

output "resource_id" {
  value       = terraform_data.app_server_old.id
  description = "Resource ID (stays same if renamed safely)."
}
