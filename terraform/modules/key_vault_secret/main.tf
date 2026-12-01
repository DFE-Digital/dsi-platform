# Write-only value: the secret value is sent to Key Vault but never stored in Terraform state.
resource "azurerm_key_vault_secret" "this" {
  name             = var.name
  key_vault_id     = var.key_vault_id
  value_wo         = var.value
  value_wo_version = var.value_version
  content_type     = var.content_type
  tags             = var.tags
}
