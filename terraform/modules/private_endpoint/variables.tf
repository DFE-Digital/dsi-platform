variable "name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "target_resource_id" {
  type = string
}

variable "subresource_name" {
  description = "Target sub-resource: vault (Key Vault), configurationStores (App Configuration)."
  type        = string
}

variable "private_dns_zone_id" {
  description = "Existing privatelink zone, e.g. privatelink.vaultcore.azure.net."
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
