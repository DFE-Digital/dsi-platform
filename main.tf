data "azurerm_client_config" "current" {}

module "naming" {
  source = "./modules/naming"

  environment_type  = var.environment_type
  environment_index = var.environment_index
  location          = var.location
  app_short_name    = var.app_short_name
  application_tier  = var.application_tier
  group_index       = var.group_index
}

locals {
  use_user_assigned = var.identity_type == "UserAssigned"
  private           = var.private_networking.enabled

  # GUESS: tag keys. Align with whatever the existing DSI resources use.
  tags = merge({
    Environment = module.naming.org_prefix
    Product     = "DfE Sign-in"
    Application = var.app_short_name
    ManagedBy   = "Terraform"
  }, var.tags)

  # Built from the name, not the resource, so the web app does not have to depend on the vault object.
  key_vault_reference = "@Microsoft.KeyVault(VaultName=${module.naming.key_vault};SecretName=${var.test_secret_name})"
}

# ---- Existing shared network (only read when private networking is on) -------------

data "azurerm_subnet" "private_endpoint" {
  count                = local.private ? 1 : 0
  name                 = var.private_networking.private_endpoint_subnet
  virtual_network_name = coalesce(var.private_networking.vnet_name, module.naming.shared_vnet)
  resource_group_name  = var.private_networking.vnet_resource_group_name
}

data "azurerm_subnet" "app_integration" {
  count                = local.private ? 1 : 0
  name                 = coalesce(var.private_networking.app_integration_subnet, module.naming.subnet)
  virtual_network_name = coalesce(var.private_networking.vnet_name, module.naming.shared_vnet)
  resource_group_name  = var.private_networking.vnet_resource_group_name
}

# ---- Resource group ---------------------------------------------------------------

module "resource_group" {
  source = "./modules/resource_group"

  name     = module.naming.resource_group
  location = var.location
  tags     = local.tags
}

# ---- Identity ---------------------------------------------------------------------

module "identity" {
  source = "./modules/user_assigned_identity"
  count  = local.use_user_assigned ? 1 : 0

  name                = module.naming.user_assigned_identity
  resource_group_name = module.resource_group.name
  location            = var.location
  tags                = local.tags
}

# ---- Key Vault (RBAC only, no access policies) --------------------------------------

module "key_vault" {
  source = "./modules/key_vault"

  name                       = module.naming.key_vault
  resource_group_name        = module.resource_group.name
  location                   = var.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  purge_protection_enabled   = var.kv_purge_protection_enabled
  soft_delete_retention_days = var.kv_soft_delete_retention_days
  private_access_only        = local.private
  allowed_ip_ranges          = local.private ? var.deployer_ip_ranges : []
  tags                       = local.tags
}

module "key_vault_private_endpoint" {
  source = "./modules/private_endpoint"
  count  = local.private ? 1 : 0

  name                = module.naming.key_vault_private_endpoint
  resource_group_name = module.resource_group.name
  location            = var.location
  subnet_id           = data.azurerm_subnet.private_endpoint[0].id
  target_resource_id  = module.key_vault.id
  subresource_name    = "vault"
  private_dns_zone_id = var.private_networking.key_vault_dns_zone_id
  tags                = local.tags
}

# ---- IAM on the vault ---------------------------------------------------------------

# The deploying SPN needs to write the test secret. Remove this (and write secrets another
# way) if the vault must hold no human/SPN data-plane access at all.
module "kv_role_deployer" {
  source = "./modules/role_assignment"

  scope                = module.key_vault.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
  description          = "Terraform deployment SPN: write the KV connection test secret"
}

# Web app identity -> Key Vault Secrets User (read secret values only).
# User-assigned: granted BEFORE the web app exists, so the reference resolves on first start.
module "kv_role_app_uami" {
  source = "./modules/role_assignment"
  count  = local.use_user_assigned ? 1 : 0

  scope                = module.key_vault.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.identity[0].principal_id
  description          = "Web app ${module.naming.app_service} reads secrets via user-assigned identity"
}

resource "time_sleep" "rbac_propagation" {
  create_duration = var.rbac_propagation_wait

  depends_on = [
    module.kv_role_deployer,
    module.kv_role_app_uami,
    module.key_vault_private_endpoint,
  ]
}

module "kv_test_secret" {
  source = "./modules/key_vault_secret"

  name         = var.test_secret_name
  key_vault_id = module.key_vault.id
  value        = var.test_secret_value
  tags         = local.tags

  depends_on = [time_sleep.rbac_propagation]
}

# ---- App Service -------------------------------------------------------------------

module "app_service_plan" {
  source = "./modules/app_service_plan"

  name                = module.naming.app_service_plan
  resource_group_name = module.resource_group.name
  location            = var.location
  sku_name            = var.app_service_plan_sku
  tags                = local.tags
}

module "web_app" {
  source = "./modules/linux_web_app"

  name                      = module.naming.app_service
  resource_group_name       = module.resource_group.name
  location                  = var.location
  service_plan_id           = module.app_service_plan.id
  identity_type             = var.identity_type
  user_assigned_identity_id = local.use_user_assigned ? module.identity[0].id : null
  virtual_network_subnet_id = local.private ? data.azurerm_subnet.app_integration[0].id : null
  dotnet_version            = var.dotnet_version
  tags                      = local.tags

  app_settings = {
    (var.test_app_setting_name) = local.key_vault_reference
  }

  # Create the app only once the secret exists and the identity's role has propagated.
  depends_on = [module.kv_test_secret]
}

# System-assigned: the identity only exists once the app does, so the role comes after.
# The first resolution attempt may fail; restart the app after apply (see README).
module "kv_role_app_system" {
  source = "./modules/role_assignment"
  count  = local.use_user_assigned ? 0 : 1

  scope                = module.key_vault.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.web_app.system_assigned_principal_id
  description          = "Web app ${module.naming.app_service} reads secrets via system-assigned identity"
}
