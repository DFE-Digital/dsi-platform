# terraform {
#   # Auth to the state storage account uses the same SPN via Entra ID (no storage keys).
#   backend "azurerm" {
#     resource_group_name  = "s141d03-tfstate-rg"
#     storage_account_name = "s141d03terraformstate"
#     container_name       = "s141d03tran-tfstate"
#     key                  = "profile-service-dev.tfstate"
#     use_azuread_auth     = true
#   }
# }
