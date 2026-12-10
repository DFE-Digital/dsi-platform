# Azure App Configuration store for the apps' non-secret settings and feature flags.
# Secrets are NOT stored here: keys can hold Key Vault references, which each app resolves with its
# own managed identity (so that app also needs Key Vault Secrets User).
#
#   - Entra ID only: access keys (local auth) are disabled, so apps read with RBAC
#     (App Configuration Data Reader) through their managed identity.
#   - Public network access off by default: reached through a private endpoint.
#   - Standard SKU: needed for private endpoints, soft delete and purge protection.
resource "azurerm_app_configuration" "this" {
  name                = var.app_configuration_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "standard"
  tags                = var.tags

  local_auth_enabled         = false
  public_network_access      = var.public_network_access_enabled ? "Enabled" : "Disabled"
  purge_protection_enabled   = var.purge_protection_enabled
  soft_delete_retention_days = var.soft_delete_retention_days

  lifecycle {
    precondition {
      condition     = length(var.app_configuration_name) >= 5 && length(var.app_configuration_name) <= 50
      error_message = "App Configuration names must be 5-50 characters."
    }
    ignore_changes = [
      value
    ]
  }
}
