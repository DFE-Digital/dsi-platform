output "name" {
  value = azurerm_key_vault_secret.this.name
}

output "versionless_id" {
  description = "Secret URI without a version, so App Service always resolves the latest."
  value       = azurerm_key_vault_secret.this.versionless_id
}
