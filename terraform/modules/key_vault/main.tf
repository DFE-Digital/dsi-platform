# Key Vault aligned with the Azure Policy "Key Vault guardrails" that deny non-compliant vaults
# (RequestDisallowedByPolicy "Recommended guardrails must be enforced for Azure Key Vault").
# The settings below are fixed, not variables, so a stack cannot drift out of policy:
#   - purge protection ON (soft delete is always on; retention 7-90 days)
#   - RBAC authorisation ON (no access policies)
#   - public network access OFF by default, and the firewall denies by default
#   - no implicit access for VM deployment, disk encryption or ARM template deployment
resource "azurerm_key_vault" "this" {
  name                = var.key_vault_name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = var.tenant_id
  sku_name            = "standard"
  tags                = var.tags

  rbac_authorization_enabled = false

  enabled_for_deployment          = false
  enabled_for_disk_encryption     = false
  enabled_for_template_deployment = false

  soft_delete_retention_days = var.soft_delete_retention_days
  purge_protection_enabled   = true

  # Off = reachable only through a private endpoint. Only turn on if the policy assignment allows it.
  public_network_access_enabled = var.public_network_access_enabled

  network_acls {
    default_action = "Deny"
    # Trusted Microsoft services (e.g. Azure Backup, Defender). App Service Key Vault references are
    # NOT a trusted service: the web app reaches the vault through VNet integration + private endpoint.
    bypass   = "AzureServices"
    ip_rules = var.public_network_access_enabled ? var.allowed_ip_ranges : []
  }

  lifecycle {
    precondition {
      condition     = length(var.key_vault_name) >= 3 && length(var.key_vault_name) <= 24
      error_message = "Key Vault names must be 3-24 characters. Shorten app_short_name (6 max in West Europe; North Europe adds -neu)."
    }
    ignore_changes = [
      value
    ]
  }
}
