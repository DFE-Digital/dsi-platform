# Remote state for dev (used once the azurerm backend is switched on in deployment/versions.tf).
# The SPN needs Storage Blob Data Contributor on the container. TODO: fill in.
resource_group_name  = "TODO-tfstate-rg"
storage_account_name = "TODOtfstate"
container_name       = "tfstate"
key                  = "profile-platform/dev.tfstate"
use_azuread_auth     = true
