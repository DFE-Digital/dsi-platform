variable "project_code" {
  description = "Project code from the Organisational Naming Standards. DSI is s141."
  type        = string
  default     = "s141"
}

variable "environment_type" {
  description = "Single character environment type: p (production), t (test) or d (development)."
  type        = string

  validation {
    condition     = contains(["p", "t", "d"], var.environment_type)
    error_message = "environment_type must be one of p, t or d."
  }
}

variable "environment_index" {
  description = "Instance of the environment, e.g. 1 becomes 01."
  type        = number
}

variable "location" {
  description = "Azure region. West Europe is primary (no suffix); North Europe is secondary (-neu)."
  type        = string

  validation {
    condition     = contains(["westeurope", "northeurope"], var.location)
    error_message = "location must be westeurope (primary) or northeurope (secondary)."
  }
}

variable "project_name" {
  description = "Project name used in app service, database, vnet and key vault names. DSI is signin."
  type        = string
  default     = "signin"
}

variable "app_short_name" {
  description = "Abbreviated application short name, e.g. pfl for Profile."
  type        = string
}

variable "application_tier" {
  description = "App Service Plan tier: samltier, prestier, midtier or backtier."
  type        = string

  validation {
    condition     = contains(["samltier", "prestier", "midtier", "backtier"], var.application_tier)
    error_message = "application_tier must be samltier, prestier, midtier or backtier."
  }
}

variable "group_index" {
  description = "App Service Plan group index (the gN in s141p01-prestier-g5-asp)."
  type        = number
}
