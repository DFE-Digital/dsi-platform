output "id" {
  value = azurerm_app_configuration.this.id
}

output "name" {
  value = azurerm_app_configuration.this.name
}

output "endpoint" {
  description = "https://<name>.azconfig.io, given to the apps as an app setting."
  value       = azurerm_app_configuration.this.endpoint
}
