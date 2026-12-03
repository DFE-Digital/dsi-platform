terraform {
  # 1.11+ for write-only attributes (the test secret value never lands in state).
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
    # Key Vault secrets are written through the ARM control plane (works with public access off).
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.14"
    }
  }
}
