# trn (sandbox): its own VNet, Service Bus and DNS. Values marked TODO/GUESS need confirming.
environment_type      = "t" # GUESS: confirm the trn prefix
environment_index     = 1   # GUESS
location              = "westeurope"
platform_short_name   = "prf"
resource_group_suffix = "-rg" # keep the same convention as dev

application_tier     = "prestier"
group_index          = 9 # GUESS: keep whatever your current dev tfvars uses, or the plan will be replaced
app_service_plan_sku = "P1v3"

kv_soft_delete_retention_days = 7

# Role assignments for the apps' identities (Key Vault, App Configuration, Service Bus).
# true: trn is expected to use an SPN that can write role assignments.
# Set to false if its first plan/apply fails with roleAssignments/write 403.
# The pipeline can override this per run (workflow input enable-role-assignments, or the
# ENABLE_ROLE_ASSIGNMENTS variable on the deploy environment) without editing this file.
enable_role_assignments = true

apps = {
  profile = {
    short_name               = "prf" # s141t01-signin-prf
    key_vault_access         = false # manager: only the internal API needs Key Vault
    app_configuration_access = true
    service_bus_roles = [
      { role = "Azure Service Bus Data Sender" },   # TODO: confirm send/receive and scope (queues/<name>)
      { role = "Azure Service Bus Data Receiver" }, # TODO
    ]
  }

  internal_api = {
    short_name               = "prfapi" # GUESS: s141t01-signin-prfapi
    key_vault_access         = true
    app_configuration_access = true
    service_bus_roles = [
      { role = "Azure Service Bus Data Sender" },   # TODO
      { role = "Azure Service Bus Data Receiver" }, # TODO
    ]
    # App setting => secret name. Secrets are created in the vault by hand, not by Terraform.
    key_vault_references = {
      # "ConnectionStrings__Example" = "example-secret"
    }
  }
}

# Existing Service Bus namespace (looked up, not managed).
service_bus = {
  namespace_name      = "TODO-trn-servicebus-namespace"
  resource_group_name = "TODO-trn-servicebus-rg"
}

# trn's own VNet (looked up, not managed). Set enabled = true once the names are confirmed.
network = {
  enabled                      = false
  vnet_resource_group_name     = "TODO-trn-network-rg"
  vnet_name                    = "s141t01-signin-shd-vnet" # naming standard; confirm
  private_endpoint_subnet      = "TODO-trn-pe-subnet"
  app_integration_subnet       = "s141t01-prestier-g9-sn" # naming standard; must be delegated to Microsoft.Web/serverFarms
  dns_zone_resource_group_name = "TODO-trn-dns-rg"        # holds privatelink.vaultcore.azure.net and privatelink.azconfig.io
}
