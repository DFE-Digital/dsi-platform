variable "scope" {
  type = string
}

variable "role_definition_name" {
  type = string
}

variable "principal_id" {
  type = string
}

variable "principal_type" {
  description = "ServicePrincipal covers managed identities and app registrations; setting it avoids replication-delay failures."
  type        = string
  default     = "ServicePrincipal"
}

variable "description" {
  type    = string
  default = null
}
