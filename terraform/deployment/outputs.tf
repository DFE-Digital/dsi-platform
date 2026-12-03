output "resource_group_name" {
  value = module.resource_group.name
}

output "web_app_name" {
  value = module.web_app.name
}

output "web_app_url" {
  value = "https://${module.web_app.default_hostname}"
}

output "key_vault_name" {
  value = module.key_vault.name
}

output "app_service_plan_name" {
  value = module.app_service_plan.name
}

output "identity_type" {
  value = var.identity_type
}

output "key_vault_reference_app_setting" {
  description = "App setting name and the reference it holds."
  value       = { (var.test_app_setting_name) = local.key_vault_reference }
}

output "verify_reference_command" {
  description = "Run after apply; status should be Resolved."
  value       = "az rest --method get --url \"https://management.azure.com${module.web_app.id}/config/configreferences/appsettings/${var.test_app_setting_name}?api-version=2023-12-01\" --query properties.status -o tsv"
}
