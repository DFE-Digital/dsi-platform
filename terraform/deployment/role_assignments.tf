# ---- RBAC for the apps' identities (all read or send/receive only) --------------------
# Gated by var.enable_role_assignments. Off = the SPN cannot write role assignments yet: nothing below
# is planned, everything else still deploys, and output.pending_role_assignments lists what an admin
# (or the next run with the switch on) must grant before the apps can read Key Vault, App Configuration
# or Service Bus.

# module "kv_secrets_user" {
#   source   = "../modules/role_assignment"
#   for_each = { for k, a in var.apps : k => a if a.key_vault_access && var.enable_role_assignments }

#   scope                = module.key_vault.id
#   role_definition_name = "Key Vault Secrets User"
#   principal_id         = module.identity[each.key].principal_id
#   description          = "${module.app_naming[each.key].app_service} reads Key Vault secrets"
# }

# resource "azurerm_key_vault_access_policy" "internal_api" {
#   key_vault_id = module.key_vault.id

#   tenant_id = data.azurerm_client_config.current.tenant_id

#   object_id = module.identity["internal_api"].principal_id

#   secret_permissions = [
#     "Get",
#     "List"
#   ]
# }

module "app_configuration_reader" {
  source   = "../modules/role_assignment"
  for_each = { for k, a in var.apps : k => a if a.app_configuration_access && var.enable_role_assignments }

  scope                = module.app_configuration.id
  role_definition_name = "App Configuration Data Reader"
  principal_id         = module.identity[each.key].principal_id
  description          = "${module.app_naming[each.key].app_service} reads App Configuration"
}

# module "service_bus_role" {
#   source   = "../modules/role_assignment"
#   for_each = var.enable_role_assignments ? local.service_bus_assignments : {}

#   scope                = each.value.scope
#   role_definition_name = each.value.role
#   principal_id         = module.identity[each.value.app].principal_id
#   description          = "${module.app_naming[each.value.app].app_service}: ${each.value.role}"
# }

# Data-plane RBAC takes a minute or two to apply; wait so the apps can read on first start.
# Skipped with the switch off: there is nothing to wait for.
resource "time_sleep" "rbac_propagation" {
  count           = var.enable_role_assignments ? 1 : 0
  create_duration = var.rbac_propagation_wait

  #   depends_on = [
  # module.kv_secrets_user,
  #     module.key_vault_private_endpoint,
  #   ]
}

module "acr_pull" {
  source   = "../modules/role_assignment"
  for_each = { for k, a in var.apps : k => a if var.enable_role_assignments }

  scope                = data.azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = module.identity[each.key].principal_id
  description          = "${module.app_naming[each.key].app_service} pulls images from ACR"
}

# resource "azurerm_role_assignment" "kv_reader" {
#   scope                = module.key_vault.id
#   role_definition_name = "Reader"
#   principal_id         = "d9e1189c-d86a-4f4b-8f02-122ac5273d00"
# }

# resource "azurerm_key_vault_secret" "internal_api_url" {
#   name         = "InternalApiClient--BaseUrl"
#   value        = "https://example.com"
#   key_vault_id = module.key_vault.id
# }
