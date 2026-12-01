variable "name" {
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
  type    = number
  default = 90
}

variable "purge_protection_enabled" {
  description = "Cannot be turned off once on. Keep true outside development."
  type        = bool
  default     = true
}

variable "private_access_only" {
  description = "Deny the public endpoint (except allowed_ip_ranges); access is via private endpoint only."
  type        = bool
  default     = false
}

variable "allowed_ip_ranges" {
  description = "Public IPs/CIDRs allowed through the firewall in private mode, e.g. the deployment agent."
  type        = list(string)
  default     = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
