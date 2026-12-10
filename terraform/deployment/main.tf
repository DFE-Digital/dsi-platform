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

# module "key_vault" {
#   source = "../modules/key_vault"

#   key_vault_name                = var.key_vault_name
#   resource_group_name           = module.resource_group.name
#   location                      = var.location
#   tenant_id                     = data.azurerm_client_config.current.tenant_id
#   soft_delete_retention_days    = var.kv_soft_delete_retention_days
#   public_network_access_enabled = false
#   tags                          = local.tags
# }

# module "key_vault_private_endpoint" {
#   source = "../modules/private_endpoint"
#   count  = local.private ? 1 : 0

#   name                = module.naming.key_vault_private_endpoint
#   resource_group_name = module.resource_group.name
#   location            = var.location
#   subnet_id           = data.azurerm_subnet.private_endpoint[0].id
#   target_resource_id  = module.key_vault.id
#   subresource_name    = "vault"
#   private_dns_zone_id = data.azurerm_private_dns_zone.key_vault[0].id
#   tags                = local.tags
# }

resource "azurerm_key_vault" "rbac_test" {
  name                = "s141d03-signin-101226-kv"
  location            = var.location
  resource_group_name = module.resource_group.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  rbac_authorization_enabled = true

  enabled_for_deployment          = false
  enabled_for_disk_encryption     = false
  enabled_for_template_deployment = false

  soft_delete_retention_days = 7
  purge_protection_enabled   = true

  public_network_access_enabled = false

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }
}

# resource "azurerm_role_assignment" "kv_reader" {
#   scope                = azurerm_key_vault.rbac_test.id
#   role_definition_name = "Reader"
#   principal_id         = "d9e1189c-d86a-4f4b-8f02-122ac5273d00"

#   principal_type = "ServicePrincipal"

#   depends_on = [
#     azurerm_key_vault.rbac_test
#   ]
# }
resource "azurerm_role_assignment" "uami_kv_test" {
  scope                = azurerm_key_vault.rbac_test.id
  role_definition_name = "Key Vault Secrets User"

  principal_id   = module.identity["internal_api"].principal_id
  principal_type = "ServicePrincipal"

  depends_on = [
    azurerm_key_vault.rbac_test
  ]
}


resource "azurerm_role_assignment" "kv_admin_test" {
  scope                = azurerm_key_vault.rbac_test.id
  role_definition_name = "Key Vault Administrator"

  principal_id   = "e4acec62-9bd9-4f8f-948b-f69cb7e34025"
  principal_type = "ServicePrincipal"

  depends_on = [
    azurerm_key_vault.rbac_test
  ]
}

# ---- App Configuration --------------------------------------------------------------

module "app_configuration" {
  source = "../modules/app_configuration"

  app_configuration_name        = var.app_configuration_name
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

# ---- App Service ---------------------------------------------------------------------

module "app_service_plan" {
  source = "../modules/app_service_plan"

  name                = module.naming.app_service_plan
  resource_group_name = module.resource_group.name
  location            = var.location
  sku_name            = var.app_service_plan_sku
  tags                = local.tags
}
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

  docker_registry_url = each.key == "internal_api" ? "https://${data.azurerm_container_registry.this.login_server}" : null

  docker_image_name = each.key == "internal_api" ? var.internal_api_image_name : null

  container_image_tag = each.key == "internal_api" ? var.image_tag : null

  # The private endpoints are listed too, so the apps still wait for them when the switch is off
  # (time_sleep has no instance then).
  depends_on = [
    time_sleep.rbac_propagation,
    # module.key_vault_private_endpoint,
  ]
}
