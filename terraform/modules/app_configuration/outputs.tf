output "id" {
  value = azurerm_app_configuration.this.id
}

output "app_configuration_name" {
  value = azurerm_app_configuration.this.app_configuration_name
}

output "endpoint" {
  description = "https://<name>.azconfig.io, given to the apps as an app setting."
  value       = azurerm_app_configuration.this.endpoint
}
