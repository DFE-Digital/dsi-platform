terraform {
  # 1.11+ for write-only attributes (the test secret value never lands in state).
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
  }

  # Partial configuration: values come from environments/<env>/backend.hcl at init time.
  # Auth to the state storage account uses the same SPN via Entra ID (no storage keys).
  # backend "azurerm" {}
}
