locals {
  use_user_assigned = var.identity_type == "UserAssigned"
}

resource "azurerm_linux_web_app" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = var.service_plan_id
  https_only          = true
  tags                = var.tags

  # Optional regional VNet integration, needed when the Key Vault only allows private access.
  virtual_network_subnet_id = var.virtual_network_subnet_id

  # Basic-auth publishing off: deployments go through Entra ID (the SPN), not publish profiles.
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false

  identity {
    type         = var.identity_type
    identity_ids = local.use_user_assigned ? [var.user_assigned_identity_id] : null
  }

  # Tells App Service which identity to use when resolving @Microsoft.KeyVault(...) references.
  # Without this, a user-assigned identity is ignored and the reference fails.
  key_vault_reference_identity_id = local.use_user_assigned ? var.user_assigned_identity_id : null

  site_config {
    always_on              = true
    ftps_state             = "Disabled"
    minimum_tls_version    = "1.2"
    http2_enabled          = true
    vnet_route_all_enabled = var.virtual_network_subnet_id != null
    health_check_path      = var.health_check_path

    container_registry_use_managed_identity = true

    container_registry_managed_identity_client_id = var.user_assigned_identity_client_id

    application_stack {
      docker_registry_url = var.docker_registry_url
      docker_image_name   = "${var.docker_image_name}:${var.container_image_tag}"
    }
  }

  app_settings = var.app_settings

  logs {
    detailed_error_messages = true
    failed_request_tracing  = true

    http_logs {
      file_system {
        retention_in_days = var.log_retention_days
        retention_in_mb   = 35
      }
    }
  }

  lifecycle {
    precondition {
      condition     = !local.use_user_assigned || var.user_assigned_identity_id != null
      error_message = "user_assigned_identity_id is required when identity_type is UserAssigned."
    }
  }
}
