variable "app_configuration_name" {
  description = "Name of the App Configuration store"
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "public_network_access_enabled" {
  description = "Keep false; the store is then reachable only through its private endpoint."
  type        = bool
  default     = false
}

variable "purge_protection_enabled" {
  description = "Once on it cannot be turned off, and a deleted store's name is held for the retention period."
  type        = bool
  default     = true
}

variable "soft_delete_retention_days" {
  description = "1-7 days."
  type        = number
  default     = 7

  validation {
    condition     = var.soft_delete_retention_days >= 1 && var.soft_delete_retention_days <= 7
    error_message = "soft_delete_retention_days must be between 1 and 7."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}
