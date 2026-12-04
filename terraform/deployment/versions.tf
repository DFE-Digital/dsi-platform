terraform {
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.15"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
  }

  # State: local for now (the pipeline commits it to the branch). When the state storage account exists,
  # uncomment and init with -backend-config=../environments/<env>/backend.hcl -migrate-state.
  # backend "azurerm" {}
}
