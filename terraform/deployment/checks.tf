# check "role_assignments_enabled" {
#   assert {
#     condition     = var.enable_role_assignments
#     error_message = "enable_role_assignments is false: the web apps deploy but cannot read Key Vault, App Configuration or Service Bus until the roles in output.pending_role_assignments are granted (by an admin, or by re-running with the switch on once the SPN can write role assignments)."
#   }
# }

# # Private Key Vault and App Configuration are only reachable from the apps through the VNet.
# check "apps_can_reach_private_services" {
#   assert {
#     condition     = local.private
#     error_message = "network.enabled is false: Key Vault and App Configuration have public access off, so the apps cannot read them until this environment's VNet values are set and network.enabled = true."
#   }
# }

# check "service_bus_configured" {
#   assert {
#     condition     = var.service_bus != null || alltrue([for a in values(var.apps) : length(a.service_bus_roles) == 0])
#     error_message = "Apps ask for Service Bus roles but var.service_bus is null, so no Service Bus access is granted."
#   }
# }
