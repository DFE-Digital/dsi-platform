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

  # Remote state. Settings come from -backend-config=../environments/<env>/backend.hcl.
  # With STATE_BACKEND=artifact the pipeline writes backend_override.tf (backend "local")
  # and keeps state in a GitHub Actions artifact instead.
  backend "azurerm" {}
}
