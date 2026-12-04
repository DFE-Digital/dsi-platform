# locals {
#   use_user_assigned = var.identity_type == "UserAssigned"
#   private           = var.private_networking.enabled

#   # GUESS: tag keys. Align with whatever the existing DSI resources use.
#   tags = merge({
#     Environment = module.naming.org_prefix
#     Product     = "DfE Sign-in"
#     Application = var.app_short_name
#     ManagedBy   = "Terraform"
#   }, var.tags)

#   # Built from the name, not the resource, so the web app does not have to depend on the vault object.
#   key_vault_reference = "@Microsoft.KeyVault(VaultName=${module.naming.key_vault};SecretName=${var.test_secret_name})"
# }
