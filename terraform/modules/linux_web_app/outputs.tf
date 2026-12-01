output "id" {
  value = azurerm_linux_web_app.this.id
}

output "name" {
  value = azurerm_linux_web_app.this.name
}

output "default_hostname" {
  value = azurerm_linux_web_app.this.default_hostname
}

output "system_assigned_principal_id" {
  description = "Object id of the system-assigned identity, or null when a user-assigned identity is used."
  value       = var.identity_type == "SystemAssigned" ? azurerm_linux_web_app.this.identity[0].principal_id : null
}
