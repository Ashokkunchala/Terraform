terraform {
  required_version = ">= 1.6.0, < 2.0.0"
}

module "greet_ashok" {
  source = "./modules/greeter"
  name   = "Ashok"
  prefix = "Welcome"
}

module "greet_team" {
  source = "./modules/greeter"
  name   = "DevOps Team"
  prefix = "Hello"
}

output "messages" {
  description = "Messages from child modules."
  value = {
    ashok = module.greet_ashok.message
    team  = module.greet_team.message
  }
}
