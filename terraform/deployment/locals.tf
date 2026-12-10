locals {
  private = var.network.enabled

  tags = merge({
    Environment = module.naming.org_prefix
    Product     = "DfE Sign-in"
    Application = var.platform_short_name
    ManagedBy   = "Terraform"
  }, var.tags)

  service_bus_fqdn = var.service_bus == null ? null : "${var.service_bus.namespace_name}.servicebus.windows.net"

  # One entry per (app, role, scope) for Service Bus.
  service_bus_assignments = var.service_bus == null ? {} : merge([
    for app_key, app in var.apps : {
      for r in app.service_bus_roles :
      "${app_key}|${r.role}|${coalesce(r.entity, "namespace")}" => {
        app   = app_key
        role  = r.role
        scope = r.entity == null ? data.azurerm_servicebus_namespace.this[0].id : "${data.azurerm_servicebus_namespace.this[0].id}/${r.entity}"
      }
    }
  ]...)

  # App settings every app gets, plus its own. AZURE_CLIENT_ID makes DefaultAzureCredential pick the
  # app's user-assigned identity.
  # app_settings = {
  #   for k, app in var.apps : k => merge(
  #     { AZURE_CLIENT_ID = module.identity[k].client_id },
  #     app.app_configuration_access ? { (var.app_configuration_endpoint_setting) = module.app_configuration.endpoint } : {},
  #     length(app.service_bus_roles) > 0 && local.service_bus_fqdn != null ? { (var.service_bus_namespace_setting) = local.service_bus_fqdn } : {},
  #     { for setting, secret in app.key_vault_references :
  #     setting => "@Microsoft.KeyVault(VaultName=${module.naming.key_vault};SecretName=${secret})" },
  #     app.app_settings,
  #   )
  # }

  # Every role the apps need, in one list. Created by the modules below when var.enable_role_assignments is
  # true; otherwise shown in output.pending_role_assignments so they can be granted by hand.
  # required_role_assignments = concat(
  #   [for k, a in var.apps : {
  #     app = k, role = "Key Vault Secrets User", scope = module.key_vault.id, principal_id = module.identity[k].principal_id
  #   } if a.key_vault_access],
  # )
}
