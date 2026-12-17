# Dev: s141d03, West Europe. Values marked TODO/GUESS need confirming.
environment_type       = "d"
environment_index      = 3
location               = "westeurope"
platform_short_name    = "prf"
resource_group_suffix  = "-rg"                         # matches the existing s141d03-prf-rg
key_vault_name         = "s141d03-signin-091226-kv"    # GUESS: matches the existing s141d03-prf-kv
resource_group_name    = "s141d03-signin-prf-rg"       # GUESS: matches the existing s141d03-prf-rg
app_configuration_name = "s141d03-signin-091226-appcs" # GUESS: matches the existing s141d03-prf-appcs

application_tier     = "prestier"
group_index          = 9 # GUESS: keep whatever your current dev tfvars uses, or the plan will be replaced
app_service_plan_sku = "P0v3"

kv_soft_delete_retention_days = 7

# Role assignments for the apps' identities (Key Vault, App Configuration, Service Bus).
# false: the current dev SPN cannot write role assignments (403 on roleAssignments/write).
# Set to true once the new RBAC-capable client ID is in the dev-deploy AZURE_CLIENT_ID variable.
# The pipeline can override this per run (workflow input enable-role-assignments, or the
# ENABLE_ROLE_ASSIGNMENTS variable on the deploy environment) without editing this file.
enable_role_assignments = true

apps = {
  profile = {
    short_name               = "profile" # existing s141d03-signin-prf
    key_vault_access         = false     # manager: only the internal API needs Key Vault
    app_configuration_access = true
    service_bus_roles        = []

    docker_image_name   = "dev/profile-internal-api"
    container_image_tag = "49629100697"
  }

  internal_api = {
    short_name               = "internalapi" # GUESS: s141d03-signin-prfapi
    key_vault_access         = true
    app_configuration_access = true
    service_bus_roles        = []
    app_configuration_access = true
    # App setting => secret name. Secrets are created in the vault by hand, not by Terraform.
    key_vault_references = {
      # "ConnectionStrings__Example" = "example-secret"
    }

    docker_image_name   = "dev/dotnet-internal-api"
    container_image_tag = "49854765671"
  }
}

app_configuration_endpoint_setting = "AzureAppConfiguration__Endpoint"

# Existing Service Bus namespace (looked up, not managed).

service_bus = null
# service_bus = {
#   namespace_name      = "TODO-dev-servicebus-namespace"
#   resource_group_name = "TODO-dev-servicebus-rg"
# }

# Dev's own VNet (looked up, not managed). Set enabled = true once the names are confirmed.
network = {
  enabled                      = false
  vnet_resource_group_name     = "TODO-dev-network-rg"
  vnet_name                    = "s141d03-signin-shd-vnet" # naming standard; confirm
  private_endpoint_subnet      = "TODO-dev-pe-subnet"
  app_integration_subnet       = "s141d03-prestier-g9-sn" # naming standard; must be delegated to Microsoft.Web/serverFarms
  dns_zone_resource_group_name = "TODO-dev-dns-rg"        # holds privatelink.vaultcore.azure.net and privatelink.azconfig.io
}

public_network_access_enabled = true # false = only private endpoints can reach Key Vault and App Configuration

# allowed_ip_ranges = [
#   "208.127.46.235/32",
#   "208.127.46.237/32",
#   "208.127.46.242/32",
#   "4.175.209.88/32",
# ]
# Used for ACR Pull role assignment. The dev SPN is used for Terraform, so it needs to be able to pull the container image from the registry.
acr_name           = "s141d03signinshdcr"
acr_resource_group = "s141d03-cr"

# Need to find this identity next
acr_identity_name           = "s141d03-signin-cr-id"
acr_identity_resource_group = "s141d03-cr"

acr_config = {
  name                = "s141d03signinshdcr",
  resource_group_name = "s141d03-cr"
}

internal_api_image_name = "dev/dotnet-internal-api"

image_tag = "49854765671"

container_image_tag = "49854765671"

tfstate_storage_account_resource_group = "s141d03-tfstate-0041226-rg"
tfstate_storage_account_name           = "s141d03terraformstatesa"

principal_type = "ServicePrincipal" # or "User" if the principal is a user account

