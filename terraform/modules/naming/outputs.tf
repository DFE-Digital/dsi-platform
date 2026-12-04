output "org_prefix" {
  description = "Org name prefix, e.g. s141d01 or s141d01-neu."
  value       = local.org_prefix
}

output "resource_group" {
  description = "<prefix>-<app>, plus resource_group_suffix (e.g. -rg) where existing groups use one."
  value       = "${local.org_prefix}-${var.app_short_name}${var.resource_group_suffix}"
}

output "app_service_plan" {
  value = "${local.org_prefix}-${var.application_tier}-g${var.group_index}-asp"
}

output "app_service" {
  value = local.app_base
}

output "subnet" {
  description = "Subnet name for this tier/group (used for App Service VNet integration)."
  value       = "${local.org_prefix}-${var.application_tier}-g${var.group_index}-sn"
}

output "shared_vnet" {
  value = "${local.org_prefix}-${var.project_name}-shd-vnet"
}

output "key_vault" {
  description = "GUESS: not in the naming standard. Must be 3-24 characters."
  value       = "${local.app_base}-kv"
}

output "user_assigned_identity" {
  description = "GUESS: not in the naming standard."
  value       = "${local.app_base}-uami"
}

output "key_vault_private_endpoint" {
  description = "GUESS: not in the naming standard."
  value       = "${local.app_base}-kv-pe"
}

output "app_configuration" {
  description = "GUESS: not in the naming standard. 5-50 characters, globally unique."
  value       = "${local.app_base}-appcs"
}

output "app_configuration_private_endpoint" {
  description = "GUESS: not in the naming standard."
  value       = "${local.app_base}-appcs-pe"
}
