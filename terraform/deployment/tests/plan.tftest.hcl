mock_provider "azurerm" {
  mock_data "azurerm_servicebus_namespace" {
    defaults = { id = "/subscriptions/0000/resourceGroups/sb-rg/providers/Microsoft.ServiceBus/namespaces/sb" }
  }
  mock_data "azurerm_client_config" {
    defaults = { tenant_id = "00000000-0000-0000-0000-000000000000" }
  }
  mock_data "azurerm_subnet" {
    defaults = { id = "/subscriptions/0000/resourceGroups/net/providers/Microsoft.Network/virtualNetworks/v/subnets/s" }
  }
  mock_data "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/0000/resourceGroups/dns/providers/Microsoft.Network/privateDnsZones/z" }
  }
}
mock_provider "time" {}

# Offline checks: `terraform init -backend=false && terraform test` (mocked Azure, no credentials).
variables {
  rbac_propagation_wait = "1s"
  environment_type      = "d"
  environment_index     = 3
  resource_group_suffix = "-rg"
  group_index           = 9
  service_bus           = { namespace_name = "sb", resource_group_name = "sb-rg" }
}

run "dev_private" {
  command = plan
  variables {
    network = {
      enabled                = true, vnet_resource_group_name = "n", vnet_name = "v", private_endpoint_subnet = "pe",
      app_integration_subnet = "int", dns_zone_resource_group_name = "dns"
    }
    apps = {
      profile = { short_name = "prf", service_bus_roles = [{ role = "Azure Service Bus Data Sender", entity = "queues/q1" }] }
      internal_api = { short_name = "prfapi", key_vault_access = true, key_vault_references = { "X__Y" = "sec" },
      service_bus_roles = [{ role = "Azure Service Bus Data Receiver" }] }
    }
  }
  assert {
    condition     = length(module.web_app) == 2 && length(module.kv_secrets_user) == 1 && length(module.app_configuration_reader) == 2
    error_message = "app/role counts wrong"
  }
  assert {
    condition     = module.naming.resource_group == "s141d03-prf-rg" && module.naming.key_vault == "s141d03-signin-prf-kv" && module.app_naming["internal_api"].app_service == "s141d03-signin-prfapi"
    error_message = "names wrong"
  }
  assert {
    condition     = local.service_bus_assignments["profile|Azure Service Bus Data Sender|queues/q1"].scope == "/subscriptions/0000/resourceGroups/sb-rg/providers/Microsoft.ServiceBus/namespaces/sb/queues/q1"
    error_message = "sb scope wrong"
  }
  assert {
    condition     = local.app_settings["internal_api"]["X__Y"] == "@Microsoft.KeyVault(VaultName=s141d03-signin-prf-kv;SecretName=sec)" && !contains(keys(local.app_settings["profile"]), "X__Y")
    error_message = "kv ref wrong"
  }
  assert {
    condition     = length(module.key_vault_private_endpoint) == 1 && length(module.app_configuration_private_endpoint) == 1
    error_message = "PEs missing"
  }
}

run "bad_kv_ref" {
  command = plan
  variables {
    apps = { a = { short_name = "x", key_vault_references = { A = "b" } } }
  }
  expect_failures = [var.apps, check.apps_can_reach_private_services]
}

# Switch off (SPN cannot write role assignments yet): no role assignments or RBAC wait, but the identities,
# Key Vault, App Configuration, private endpoints, plan and both web apps are still planned, and every
# skipped role is listed in pending_role_assignments.
run "role_assignments_off" {
  command = plan
  variables {
    enable_role_assignments = false
    network = {
      enabled                = true, vnet_resource_group_name = "n", vnet_name = "v", private_endpoint_subnet = "pe",
      app_integration_subnet = "int", dns_zone_resource_group_name = "dns"
    }
    apps = {
      profile = { short_name = "prf", service_bus_roles = [{ role = "Azure Service Bus Data Sender" }] }
      internal_api = { short_name = "prfapi", key_vault_access = true,
      service_bus_roles = [{ role = "Azure Service Bus Data Receiver" }] }
    }
  }
  assert {
    condition = (length(module.kv_secrets_user) == 0 && length(module.app_configuration_reader) == 0 &&
    length(module.service_bus_role) == 0 && length(time_sleep.rbac_propagation) == 0)
    error_message = "role assignments or RBAC wait still planned with the switch off"
  }
  assert {
    condition = (length(module.web_app) == 2 && length(module.identity) == 2 &&
    length(module.key_vault_private_endpoint) == 1 && length(module.app_configuration_private_endpoint) == 1)
    error_message = "web apps, identities or private endpoints missing with the switch off"
  }
  assert {
    condition     = length(output.pending_role_assignments) == 5 && length(output.service_bus_role_assignments) == 0
    error_message = "pending roles should list 1 KV + 2 App Config + 2 Service Bus"
  }
  expect_failures = [check.role_assignments_enabled]
}

run "role_assignments_on" {
  command = plan
  variables {
    network = {
      enabled                = true, vnet_resource_group_name = "n", vnet_name = "v", private_endpoint_subnet = "pe",
      app_integration_subnet = "int", dns_zone_resource_group_name = "dns"
    }
    apps = {
      profile = { short_name = "prf", service_bus_roles = [{ role = "Azure Service Bus Data Sender" }] }
    }
  }
  assert {
    condition     = length(time_sleep.rbac_propagation) == 1 && length(module.service_bus_role) == 1 && length(output.pending_role_assignments) == 0
    error_message = "switch on should create roles and the wait, with nothing pending"
  }
}
