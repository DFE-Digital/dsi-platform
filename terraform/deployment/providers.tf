# No credentials in code. The deployment SPN comes from environment variables:
#   ARM_TENANT_ID, ARM_SUBSCRIPTION_ID, ARM_CLIENT_ID and ARM_USE_OIDC=true (GitHub Actions).
provider "azurerm" {
  features {
    key_vault {
      # Never purge on destroy: secrets are managed outside Terraform and must survive.
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
    app_configuration {
      purge_soft_delete_on_destroy = false
      recover_soft_deleted         = false
    }
  }

  storage_use_azuread             = true
  resource_provider_registrations = "none"
}
