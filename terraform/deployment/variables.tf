# ---- Naming (see modules/naming) --------------------------------------------

variable "environment_type" {
  description = "p, t or d."
  type        = string
}

variable "environment_index" {
  description = "Environment instance, e.g. 1 for s141d01."
  type        = number
}

variable "location" {
  description = "westeurope (primary, active) or northeurope (secondary, passive)."
  type        = string
  default     = "westeurope"
}

variable "app_short_name" {
  description = "Application short name used in resource names."
  type        = string
}

variable "application_tier" {
  description = "App Service Plan tier for this app."
  type        = string
  default     = "prestier"
}

variable "group_index" {
  description = "App Service Plan group index."
  type        = number
}

# ---- App Service ---------------------------------------------------------------

variable "app_service_plan_sku" {
  type    = string
  default = "P1v3"
}

variable "identity_type" {
  description = "UserAssigned (default, role is granted before the app starts) or SystemAssigned."
  type        = string
  default     = "UserAssigned"
}

variable "dotnet_version" {
  type    = string
  default = "8.0"
}

# ---- Key Vault -----------------------------------------------------------------

variable "kv_public_network_access_enabled" {
  description = "Keep false: the Key Vault guardrail policy denies vaults with public access. Access is then via private endpoint only."
  type        = bool
  default     = false
}

variable "test_secret_expiration_date" {
  description = "RFC 3339 expiry for the test secret (Key Vault guardrail: secrets must expire)."
  type        = string
  default     = "2027-12-31T00:00:00Z"
}

variable "kv_soft_delete_retention_days" {
  type    = number
  default = 90
}

variable "test_secret_name" {
  description = "Secret the web app reads through a Key Vault reference to prove the connection."
  type        = string
  default     = "kv-connection-test"
}

variable "test_secret_value" {
  description = "Not a real secret: a marker string you expect to see once the reference resolves."
  type        = string
  default     = "Key Vault reference resolved via managed identity"
}

variable "test_app_setting_name" {
  description = "App setting (environment variable) that holds the Key Vault reference."
  type        = string
  default     = "KV_CONNECTION_TEST"
}

variable "deployer_ip_ranges" {
  description = "Public IPs of the machine/runner running Terraform. Only used when private_networking.enabled, so the SPN can still write the test secret."
  type        = list(string)
  default     = []
}

variable "rbac_propagation_wait" {
  description = "Pause after role assignments so data-plane RBAC has propagated before the secret is written and the app starts."
  type        = string
  default     = "90s"
}

# ---- Private networking (matches the architecture: KV behind private endpoints) ----

variable "private_networking" {
  description = <<-EOT
    When enabled: Key Vault public access is denied (except deployer_ip_ranges), a private endpoint is
    created in an existing subnet, and the web app gets VNet integration with all traffic routed via the VNet.
    All network resources are EXISTING shared resources looked up by name; nothing in the shared vnet is created.
  EOT
  type = object({
    enabled                  = bool
    vnet_resource_group_name = optional(string)
    vnet_name                = optional(string) # defaults to the naming standard <prefix>-signin-shd-vnet
    private_endpoint_subnet  = optional(string)
    app_integration_subnet   = optional(string) # defaults to <prefix>-<tier>-g<n>-sn
    key_vault_dns_zone_id    = optional(string) # resource id of privatelink.vaultcore.azure.net
  })
  default = {
    enabled = false
  }

  validation {
    condition = !var.private_networking.enabled || (
      var.private_networking.vnet_resource_group_name != null &&
      var.private_networking.private_endpoint_subnet != null &&
      var.private_networking.key_vault_dns_zone_id != null
    )
    error_message = "With private_networking.enabled, set vnet_resource_group_name, private_endpoint_subnet and key_vault_dns_zone_id."
  }
}

# ---- Tags ------------------------------------------------------------------------

variable "tags" {
  description = "Extra tags merged over the defaults."
  type        = map(string)
  default     = {}
}

variable "resource_group_name" {
  type = string
}

