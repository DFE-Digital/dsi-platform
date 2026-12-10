# Existing resources this deployment uses but does not own. Nothing here is created or changed.

data "azurerm_client_config" "current" {}

# ---- Each environment's own network (dev and trn have separate VNets) ----

data "azurerm_subnet" "private_endpoint" {
  count                = local.private ? 1 : 0
  name                 = var.network.private_endpoint_subnet
  virtual_network_name = var.network.vnet_name
  resource_group_name  = var.network.vnet_resource_group_name
}

data "azurerm_subnet" "app_integration" {
  count                = local.private ? 1 : 0
  name                 = var.network.app_integration_subnet
  virtual_network_name = var.network.vnet_name
  resource_group_name  = var.network.vnet_resource_group_name
}

data "azurerm_private_dns_zone" "key_vault" {
  count               = local.private ? 1 : 0
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = var.network.dns_zone_resource_group_name
}

data "azurerm_private_dns_zone" "app_configuration" {
  count               = local.private ? 1 : 0
  name                = "privatelink.azconfig.io"
  resource_group_name = var.network.dns_zone_resource_group_name
}

# ---- Shared Service Bus ----

data "azurerm_servicebus_namespace" "this" {
  count               = var.service_bus == null ? 0 : 1
  name                = var.service_bus.namespace_name
  resource_group_name = var.service_bus.resource_group_name
}

# ---- Existing User Assigned Identity for ACR Pull ----
data "azurerm_user_assigned_identity" "acr" {
  name                = var.acr_identity_name
  resource_group_name = var.acr_identity_resource_group
}

data "azurerm_container_registry" "this" {
  name                = var.acr_name
  resource_group_name = var.acr_resource_group
}

data "azurerm_storage_account" "tfstate" {
  name                = var.tfstate_storage_account_name
  resource_group_name = var.tfstate_storage_account_resource_group
}
