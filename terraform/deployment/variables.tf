# ---- Naming (modules/naming) -----------------------------------------------------

variable "environment_type" {
  description = "p, t or d (naming standard)."
  type        = string
}

variable "environment_index" {
  description = "Environment instance: 3 gives s141d03."
  type        = number
}

variable "location" {
  description = "westeurope (primary) or northeurope (secondary, adds -neu)."
  type        = string
  default     = "westeurope"
}

variable "platform_short_name" {
  description = "Short name for the shared resources (resource group, Key Vault, App Configuration, plan). Profile is prf."
  type        = string
  default     = "prf"
}

variable "resource_group_suffix" {
  description = "Appended to the resource group name; existing dev groups use -rg."
  type        = string
  default     = ""
}

variable "application_tier" {
  description = "App Service Plan tier: samltier, prestier, midtier or backtier."
  type        = string
  default     = "prestier"
}

variable "group_index" {
  description = "App Service Plan group index (the gN in <prefix>-prestier-g5-asp)."
  type        = number
}

# ---- App Service -------------------------------------------------------------------

variable "app_service_plan_sku" {
  type    = string
  default = "P1v3"
}

variable "dotnet_version" {
  type    = string
  default = "8.0"
}

variable "apps" {
  description = <<-EOT
    The web apps. Each gets its own user-assigned identity and only the access listed here.
      short_name               name part: <prefix>-signin-<short_name>
      key_vault_access         Key Vault Secrets User on the vault (read secret values)
      app_configuration_access App Configuration Data Reader on the store
      service_bus_roles        roles on the existing Service Bus. entity = null scopes to the namespace,
                               or "queues/<name>" / "topics/<name>" scopes to one entity
      key_vault_references     app setting name => secret name, resolved as @Microsoft.KeyVault(...).
                               The secrets themselves are created outside Terraform.
      app_settings             extra plain app settings
      health_check_path        e.g. /healthcheck, once the app has one
  EOT
  type = map(object({
    short_name               = string
    key_vault_access         = optional(bool, false)
    app_configuration_access = optional(bool, true)
    service_bus_roles = optional(list(object({
      role   = string
      entity = optional(string)
    })), [])
    key_vault_references = optional(map(string), {})
    app_settings         = optional(map(string), {})
    health_check_path    = optional(string)
    docker_image_name    = string
    container_image_tag  = string
  }))

  validation {
    condition = alltrue(flatten([for a in values(var.apps) : [for r in a.service_bus_roles : contains(
      ["Azure Service Bus Data Sender", "Azure Service Bus Data Receiver", "Azure Service Bus Data Owner"], r.role
    )]]))
    error_message = "service_bus_roles.role must be Azure Service Bus Data Sender, Data Receiver or Data Owner."
  }

  validation {
    condition = alltrue(flatten([for a in values(var.apps) : [for r in a.service_bus_roles :
    r.entity == null || can(regex("^(queues|topics)/[A-Za-z0-9._-]+$", r.entity))]]))
    error_message = "service_bus_roles.entity must be null, queues/<name> or topics/<name>."
  }

  validation {
    condition     = alltrue([for a in values(var.apps) : length(a.key_vault_references) == 0 || a.key_vault_access])
    error_message = "An app with key_vault_references needs key_vault_access = true."
  }
}

# ---- Key Vault -----------------------------------------------------------------------

variable "kv_soft_delete_retention_days" {
  description = "7-90. Purge protection is always on (policy)."
  type        = number
  default     = 90
}

# ---- App Configuration ---------------------------------------------------------------

variable "app_configuration_purge_protection_enabled" {
  type    = bool
  default = true
}

variable "app_configuration_soft_delete_retention_days" {
  type    = number
  default = 7
}

variable "app_configuration_endpoint_setting" {
  description = "App setting that carries the App Configuration endpoint to the apps."
  type        = string
  default     = "AppConfiguration__Endpoint"
}

# ---- Existing Service Bus (looked up, not managed) ------------------------------------

variable "service_bus" {
  description = "Existing Service Bus namespace the apps get RBAC on. null = no Service Bus access."
  type = object({
    namespace_name      = string
    resource_group_name = string
  })
  default = null
}

variable "service_bus_namespace_setting" {
  description = "App setting that carries <namespace>.servicebus.windows.net to the apps."
  type        = string
  default     = "ServiceBus__FullyQualifiedNamespace"
}

# ---- Existing network (per environment; looked up, not managed) -----------------------

variable "network" {
  description = <<-EOT
    Each environment's own existing VNet. When enabled: private endpoints for Key Vault and App Configuration
    go in private_endpoint_subnet, and both apps get VNet integration (all outbound through the VNet) on
    app_integration_subnet, which must be delegated to Microsoft.Web/serverFarms. The privatelink DNS zones
    (privatelink.vaultcore.azure.net, privatelink.azconfig.io) are looked up in dns_zone_resource_group_name.
  EOT
  type = object({
    enabled                      = bool
    vnet_resource_group_name     = optional(string)
    vnet_name                    = optional(string)
    private_endpoint_subnet      = optional(string)
    app_integration_subnet       = optional(string)
    dns_zone_resource_group_name = optional(string)
  })
  default = { enabled = false }

  validation {
    condition = !var.network.enabled || alltrue([for v in [
      var.network.vnet_resource_group_name, var.network.vnet_name, var.network.private_endpoint_subnet,
      var.network.app_integration_subnet, var.network.dns_zone_resource_group_name
    ] : v != null])
    error_message = "With network.enabled, set vnet_resource_group_name, vnet_name, private_endpoint_subnet, app_integration_subnet and dns_zone_resource_group_name."
  }
}

variable "enable_role_assignments" {
  description = <<-EOT
    true  = Terraform grants the apps' identities their roles (Key Vault Secrets User, App Configuration
            Data Reader, Service Bus Data Sender/Receiver). The deployment SPN needs
            Microsoft.Authorization/roleAssignments/write on those scopes (e.g. Role Based Access Control
            Administrator, ideally with a condition limiting it to these roles).
    false = skip every role assignment and the RBAC wait. The resource group, identities, Key Vault,
            App Configuration, private endpoints, plan and web apps still deploy; the apps just cannot read
            their dependencies until the roles in output.pending_role_assignments are granted.
    Note: turning it off after the roles were created by Terraform plans their deletion.
  EOT
  type        = bool
  default     = true
}

variable "rbac_propagation_wait" {
  description = "Pause after role assignments so data-plane RBAC is live before the apps start."
  type        = string
  default     = "90s"
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "resource_group_name" {
  type = string
}
variable "key_vault_name" {
  type = string
}

# ---- ACR Pull (existing user-assigned identity, looked up, not managed) ----------------
variable "acr_name" {
  description = "Azure Container Registry name"
  type        = string
}

variable "acr_resource_group" {
  description = "Resource group containing the Azure Container Registry"
  type        = string
}

variable "acr_identity_name" {
  description = "User Assigned Managed Identity used for ACR pulls"
  type        = string
}

variable "acr_identity_resource_group" {
  description = "Resource group containing the ACR pull identity"
  type        = string
}

variable "acr_config" {
  type = object({ name = string, resource_group_name = string })
}

#Application settings for the apps. These are merged with the Key Vault references and the App Configuration endpoint setting.
variable "app_configuration_name" {
  description = "Name of the App Configuration store"
  type        = string
}
variable "docker_registry_url" {
  type    = string
  default = null
}

variable "docker_image_name" {
  type    = string
  default = null
}

variable "container_image_tag" {
  type    = string
  default = "latest"
}

variable "image_tag" {
  type    = string
  default = "latest"
}

variable "internal_api_image_name" {
  type    = string
  default = "internal-api"
}

variable "tfstate_storage_account_name" {
  type = string
}

variable "tfstate_storage_account_resource_group" {
  type = string
}

variable "principal_type" {
  description = "ServicePrincipal covers managed identities and app registrations; setting it avoids replication-delay failures."
  type        = string
  default     = "ServicePrincipal"
}

variable "public_network_access_enabled" {
  description = "Keep false to satisfy the Key Vault guardrail policy. When true, the firewall still denies by default and only allowed_ip_ranges get through."
  type        = bool
  default     = false
}

variable "container_registry_managed_identity_client_id" {
  type    = string
  default = null
}

