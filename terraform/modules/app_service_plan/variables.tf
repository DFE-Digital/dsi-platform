variable "name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "sku_name" {
  description = "Plan SKU. The architecture diagram uses P1v3 for prestier and midtier plans."
  type        = string
  default     = "P1v3"
}

variable "worker_count" {
  type    = number
  default = 1
}

variable "tags" {
  type    = map(string)
  default = {}
}
