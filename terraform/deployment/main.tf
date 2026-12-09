# Profile platform: profile web app + internal API web app, sharing one plan, Key Vault and App Configuration,
# with RBAC to an existing Service Bus. Every app has its own user-assigned identity and only the access
# its entry in var.apps asks for. The deployment SPN gets NO data-plane access: Terraform never reads or
# writes secrets, keys or messages.

module "naming" {
  source = "../modules/naming"

  environment_type      = var.environment_type
  environment_index     = var.environment_index
  location              = var.location
  app_short_name        = var.platform_short_name
  application_tier      = var.application_tier
  group_index           = var.group_index
  resource_group_suffix = var.resource_group_suffix
}

# Per-app names (web app, identity) from the same standard.
module "app_naming" {
  source   = "../modules/naming"
  for_each = var.apps

  environment_type  = var.environment_type
  environment_index = var.environment_index
  location          = var.location
  app_short_name    = each.value.short_name
  application_tier  = var.application_tier
  group_index       = var.group_index
}

# ---- Resource group and identities ---------------------------------------------------

module "resource_group" {
  source = "../modules/resource_group"

  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = local.tags
}

module "identity" {
  source   = "../modules/user_assigned_identity"
  for_each = var.apps

  name                = module.app_naming[each.key].user_assigned_identity
  resource_group_name = module.resource_group.name
  location            = var.location
  tags                = local.tags
}

# ---- Key Vault (secrets created outside Terraform) ------------------------------------

module "key_vault" {
  source = "../modules/key_vault"

  key_vault_name                = var.key_vault_name
  resource_group_name           = module.resource_group.name
  location                      = var.location
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  soft_delete_retention_days    = var.kv_soft_delete_retention_days
  public_network_access_enabled = false
  tags                          = local.tags
}

module "key_vault_private_endpoint" {
  source = "../modules/private_endpoint"
  count  = local.private ? 1 : 0

  name                = module.naming.key_vault_private_endpoint
  resource_group_name = module.resource_group.name
  location            = var.location
  subnet_id           = data.azurerm_subnet.private_endpoint[0].id
  target_resource_id  = module.key_vault.id
  subresource_name    = "vault"
  private_dns_zone_id = data.azurerm_private_dns_zone.key_vault[0].id
  tags                = local.tags
}

# ---- App Configuration --------------------------------------------------------------

module "app_configuration" {
  source = "../modules/app_configuration"

  name                          = module.naming.app_configuration
  resource_group_name           = module.resource_group.name
  location                      = var.location
  public_network_access_enabled = false
  purge_protection_enabled      = var.app_configuration_purge_protection_enabled
  soft_delete_retention_days    = var.app_configuration_soft_delete_retention_days
  tags                          = local.tags
}

module "app_configuration_private_endpoint" {
  source = "../modules/private_endpoint"
  count  = local.private ? 1 : 0

  name                = module.naming.app_configuration_private_endpoint
  resource_group_name = module.resource_group.name
  location            = var.location
  subnet_id           = data.azurerm_subnet.private_endpoint[0].id
  target_resource_id  = module.app_configuration.id
  subresource_name    = "configurationStores"
  private_dns_zone_id = data.azurerm_private_dns_zone.app_configuration[0].id
  tags                = local.tags
}

# ---- RBAC for the apps' identities (all read or send/receive only) --------------------
# Gated by var.enable_role_assignments. Off = the SPN cannot write role assignments yet: nothing below
# is planned, everything else still deploys, and output.pending_role_assignments lists what an admin
# (or the next run with the switch on) must grant before the apps can read Key Vault, App Configuration
# or Service Bus.

module "kv_secrets_user" {
  source   = "../modules/role_assignment"
  for_each = { for k, a in var.apps : k => a if a.key_vault_access && var.enable_role_assignments }

  scope                = module.key_vault.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.identity[each.key].principal_id
  description          = "${module.app_naming[each.key].app_service} reads Key Vault secrets"
}

# module "app_configuration_reader" {
#   source   = "../modules/role_assignment"
#   for_each = { for k, a in var.apps : k => a if a.app_configuration_access && var.enable_role_assignments }

#   scope                = module.app_configuration.id
#   role_definition_name = "App Configuration Data Reader"
#   principal_id         = module.identity[each.key].principal_id
#   description          = "${module.app_naming[each.key].app_service} reads App Configuration"
# }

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

  depends_on = [
    module.kv_secrets_user,
    module.key_vault_private_endpoint,
  ]
}

# ---- App Service ---------------------------------------------------------------------

module "app_service_plan" {
  source = "../modules/app_service_plan"

  name                = module.naming.app_service_plan
  resource_group_name = module.resource_group.name
  location            = var.location
  sku_name            = var.app_service_plan_sku
  tags                = local.tags
}

# module "acr_pull" {
#   source = "../modules/role_assignment"

#   for_each = {
#     for k, a in var.apps :
#     k => a
#     if a.acr_pull_access && var.enable_role_assignments
#   }

#   scope                = data.azurerm_container_registry.this.id
#   role_definition_name = "AcrPull"
#   principal_id         = module.identity[each.key].principal_id

#   description = "${module.app_naming[each.key].app_service} pulls container images from ACR"
# }

module "web_app" {
  source   = "../modules/linux_web_app"
  for_each = var.apps

  name                      = module.app_naming[each.key].app_service
  resource_group_name       = module.resource_group.name
  location                  = var.location
  service_plan_id           = module.app_service_plan.id
  identity_type             = "UserAssigned"
  user_assigned_identity_id = module.identity[each.key].id
  virtual_network_subnet_id = local.private ? data.azurerm_subnet.app_integration[0].id : null
  dotnet_version            = var.dotnet_version
  health_check_path         = each.value.health_check_path
  app_settings              = null
  tags                      = local.tags

  # The private endpoints are listed too, so the apps still wait for them when the switch is off
  # (time_sleep has no instance then).
  depends_on = [
    time_sleep.rbac_propagation,
    module.key_vault_private_endpoint,
  ]
}
