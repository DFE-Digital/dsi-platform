resource "azurerm_key_vault" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = var.tenant_id
  sku_name            = "standard"
  tags                = var.tags

  # RBAC only: no access policies exist, so the only way in is an Entra ID identity
  # (the web app's managed identity) holding a data-plane role on this vault.
  rbac_authorization_enabled = true

  # Nothing else may pull secrets out of this vault implicitly.
  enabled_for_deployment          = false
  enabled_for_disk_encryption     = false
  enabled_for_template_deployment = false

  soft_delete_retention_days = var.soft_delete_retention_days
  purge_protection_enabled   = var.purge_protection_enabled

  # Public endpoint is off unless the deploying agent needs to reach it from listed IPs.
  public_network_access_enabled = var.private_access_only ? length(var.allowed_ip_ranges) > 0 : true

  network_acls {
    # In private mode the vault denies everything except its private endpoint and listed IPs.
    # "AzureServices" bypass is NOT used: App Service is not a trusted service for KV references.
    # default_action = var.private_access_only ? "Deny" : "Allow"
    # bypass         = "None"
    # ip_rules       = var.allowed_ip_ranges

    default_action = "Deny"
    bypass         = "None"
    ip_rules       = []

  }

  lifecycle {
    precondition {
      condition     = length(var.name) >= 3 && length(var.name) <= 24
      error_message = "Key Vault names must be 3-24 characters. Shorten app_short_name (6 max in West Europe; North Europe adds -neu)."
    }
  }
}
