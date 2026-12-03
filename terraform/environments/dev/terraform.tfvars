# Development: s141d01, West Europe (primary, active).
environment_type  = "d"
environment_index = 3
location          = "westeurope"

resource_group_name = "s141d03-prf-rg"

# GUESS: "profileservice" keeps this PoC away from the live Profile app (s141d01-signin-pfl).
# Set to "pfl" only when baking this into Profile itself (names would then collide with existing resources).
# Max 6 characters: Key Vault names are limited to 24 and "<prefix>-signin-<app>-kv" uses 18 already.
# North Europe (-neu) leaves only 2, so the KV pattern there is an OPEN QUESTION (plan fails fast if too long).
app_short_name = "prf"

# Profile sits on prestier g5 in the architecture diagram.
# GUESS: g9 so the PoC plan cannot be mistaken for an existing shared plan.
application_tier = "prestier"
group_index      = 9

app_service_plan_sku = "P1v3"
identity_type        = "UserAssigned"

# Development only: lets you destroy and recreate with the same vault name.
kv_purge_protection_enabled   = false
kv_soft_delete_retention_days = 7

# Test secret expiry (policy: secrets must have an expiration date).
test_secret_expiration_date = "2027-12-31T00:00:00Z"

# Off for the first run: public endpoint, but data access still requires RBAC (managed identity).
# Turn on once the shared vnet/subnet/DNS zone names below are confirmed (all GUESSES).
private_networking = {
  enabled                  = false
  vnet_resource_group_name = "s141d01-shd"                                                                                                                 # GUESS
  vnet_name                = "s141d01-signin-shd-vnet"                                                                                                     # from the naming standard
  private_endpoint_subnet  = "s141d01-signin-shd-pe-sn"                                                                                                    # GUESS
  app_integration_subnet   = "s141d01-prestier-g9-sn"                                                                                                      # naming standard; must exist and be delegated to Microsoft.Web/serverFarms
  key_vault_dns_zone_id    = "/subscriptions/<sub-id>/resourceGroups/<dns-rg>/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net" # TODO
}

# Public IP(s) of whatever runs Terraform, only used when private_networking.enabled.
deployer_ip_ranges = []

tags = {
  Environment = "Tran"
  Product     = "DfE Sign-in"
  ManagedBy   = "Terraform"
  Function    = "Profile Service"
}


