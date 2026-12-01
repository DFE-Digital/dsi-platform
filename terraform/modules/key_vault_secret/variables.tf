variable "name" {
  type = string
}

variable "key_vault_id" {
  type = string
}

variable "value" {
  type      = string
  sensitive = true
  ephemeral = true
}

variable "value_version" {
  description = "Bump this to push a new value (write-only values are not diffed)."
  type        = number
  default     = 1
}

variable "content_type" {
  type    = string
  default = "text/plain"
}

variable "tags" {
  type    = map(string)
  default = {}
}
