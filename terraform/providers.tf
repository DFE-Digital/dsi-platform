# No credentials in code. The service principal is supplied through environment variables:
#
#   ARM_TENANT_ID, ARM_SUBSCRIPTION_ID, ARM_CLIENT_ID
#   and either ARM_USE_OIDC=true (GitHub Actions federated credential, preferred)
#   or ARM_CLIENT_SECRET (local runs / pipelines without OIDC).
#
# See README.md for the full set and the roles the SPN needs.
provider "azurerm" {
  features {
    key_vault {
      # Leave soft-deleted vaults and secrets in place on destroy; purging is a deliberate manual step.
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }

  # Use Entra ID for the state/storage data plane, not shared keys.
  storage_use_azuread = true

  # The deployment SPN usually cannot register resource providers at subscription scope.
  resource_provider_registrations = "none"
}
