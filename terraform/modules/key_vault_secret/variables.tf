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

variable "expiration_date" {
  description = "RFC 3339 expiry, e.g. 2027-12-31T00:00:00Z. Required by the Key Vault guardrail policy. Rotate before it passes."
  type        = string

  validation {
    condition     = can(provider::time::rfc3339_parse(var.expiration_date))
    error_message = "expiration_date must be an RFC 3339 timestamp, e.g. 2027-12-31T00:00:00Z."
  }
}

