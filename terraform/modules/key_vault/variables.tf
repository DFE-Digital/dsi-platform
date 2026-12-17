variable "key_vault_name" {
  type = string
}


variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "tenant_id" {
  type = string
}

variable "soft_delete_retention_days" {
  description = "Soft-delete retention (7-90). Purge protection is always on, so a deleted vault name is reserved for this long."
  type        = number
  default     = 90

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

variable "public_network_access_enabled" {
  description = "Keep false to satisfy the Key Vault guardrail policy. When true, the firewall still denies by default and only allowed_ip_ranges get through."
  type        = bool
  default     = false
}

variable "allowed_ip_ranges" {
  description = "Public IPs/CIDRs allowed through the firewall. Ignored while public network access is disabled."
  type        = list(string)
  default     = []
}

variable "keyvault_default_action" {
  description = "Keyvault default action"
  type        = string
  default     = "Deny"
}

variable "tags" {
  type    = map(string)
  default = {}
}
