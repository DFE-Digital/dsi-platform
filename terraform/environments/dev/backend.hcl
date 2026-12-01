# TODO: point at the existing Terraform state storage. All values below are placeholders.
resource_group_name  = "<state-rg>"
storage_account_name = "<statestorageaccount>"
container_name       = "tfstate"
key                  = "s141d01/kvpoc.tfstate"
use_azuread_auth     = true
