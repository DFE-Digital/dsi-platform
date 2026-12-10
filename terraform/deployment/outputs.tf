output "resource_group_name" {
  value = module.resource_group.name
}

# output "key_vault_name" {
#   value = module.key_vault.name
# }

# output "key_vault_uri" {
#   value = module.key_vault.vault_uri
# }

# output "app_configuration_endpoint" {
#   value = module.app_configuration.endpoint
# }

output "web_apps" {
  description = "Per app: name, URL and the identity's client id (what the app authenticates as)."
  value = {
    for k, w in module.web_app : k => {
      name      = w.name
      url       = "https://${w.default_hostname}"
      client_id = module.identity[k].client_id
    }
  }
}

output "role_assignments_enabled" {
  description = "Whether this run created the apps' role assignments (var.enable_role_assignments)."
  value       = var.enable_role_assignments
}

# output "service_bus_role_assignments" {
#   description = "Which app got which Service Bus role, and on what scope. Empty when role assignments are switched off."
#   value       = { for k, v in local.service_bus_assignments : k => v.scope if var.enable_role_assignments }
# }

# output "pending_role_assignments" {
#   description = "Roles NOT granted because enable_role_assignments is false: app, role, scope and the identity's principal id. Empty when the switch is on."
#   value       = [for r in local.required_role_assignments : r if !var.enable_role_assignments]
# }
