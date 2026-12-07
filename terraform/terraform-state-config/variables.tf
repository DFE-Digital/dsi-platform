variable "subscription_id" { type = string }
variable "environment" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "storage_account_name" { type = string }
variable "container_name" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

# variable "principal_id" {
#   description = "The object ID of the principal (user, group, or service principal) to assign the role to."
#   type        = string
# }



