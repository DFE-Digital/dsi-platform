# terraform {
#   # Auth to the state storage account uses the same SPN via Entra ID (no storage keys).


#   # Remote state. Settings come from -backend-config=../environments/<env>/backend.hcl.
#   # With STATE_BACKEND=artifact the pipeline writes backend_override.tf (backend "local")
#   # and keeps state in a GitHub Actions artifact instead.

#   backend "azurerm" {
#     resource_group_name  = "s141d03-tfstate-rg"
#     storage_account_name = "s141d03terraformstate"
#     container_name       = "s141d03tran-tfstate"
#     key                  = "profile-service-dev.tfstate"
#     use_azuread_auth     = true
#   }
# }
