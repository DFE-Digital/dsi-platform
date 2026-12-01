output "id" {
  value = azurerm_user_assigned_identity.this.id
}

output "principal_id" {
  description = "Object id of the identity, used for role assignments."
  value       = azurerm_user_assigned_identity.this.principal_id
}

output "client_id" {
  value = azurerm_user_assigned_identity.this.client_id
}
