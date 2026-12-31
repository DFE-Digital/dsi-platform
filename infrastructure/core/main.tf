resource "azurerm_resource_group" "core" {
  name     = "rg-core-${var.environment}"
  location = var.location
}
