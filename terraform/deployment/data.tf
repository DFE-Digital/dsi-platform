data "azurerm_client_config" "current" {}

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
