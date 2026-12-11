terraform {
  required_version = ">= 1.6.0, < 2.0.0"
}

# STEP 2 (AFTER): renamed Terraform address safely using moved block
moved {
  from = terraform_data.app_server_old
  to   = terraform_data.app_server
}

resource "terraform_data" "app_server" {
  input = {
    name = "web-server-01"
    role = "frontend"
  }
}

output "resource_id" {
  value       = terraform_data.app_server.id
  description = "Resource ID (stays same if renamed safely)."
}
