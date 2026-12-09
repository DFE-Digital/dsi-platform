variable "name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "service_plan_id" {
  type = string
}

variable "identity_type" {
  description = "SystemAssigned or UserAssigned."
  type        = string
  default     = "UserAssigned"

  validation {
    condition     = contains(["SystemAssigned", "UserAssigned"], var.identity_type)
    error_message = "identity_type must be SystemAssigned or UserAssigned."
  }
}

variable "user_assigned_identity_id" {
  description = "Resource id of the user-assigned identity. Required when identity_type is UserAssigned."
  type        = string
  default     = null
}

variable "virtual_network_subnet_id" {
  description = "Subnet for regional VNet integration (delegated to Microsoft.Web/serverFarms). Null to skip."
  type        = string
  default     = null
}

variable "dotnet_version" {
  description = "GUESS: .NET version for the stack. Profile is moving to .NET; change to match the app."
  type        = string
  default     = "8.0"
}

variable "app_settings" {
  type    = map(string)
  default = {}
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "health_check_path" {
  description = "Health probe path, e.g. /healthcheck. Null until an app is deployed (PoC has none)."
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "Retention for App Service file-system HTTP logs."
  type        = number
  default     = 7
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
  default = null
}

variable "container_registry_managed_identity_client_id" {
  type    = string
  default = null
}
