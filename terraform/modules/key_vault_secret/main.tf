# The secret is written through Azure Resource Manager (Microsoft.KeyVault/vaults/secrets), not the
# Key Vault data plane. ARM is not blocked by the vault firewall, so the deployment runner does not
# need network line of sight to a private vault, and the deploying SPN needs no data-plane role.
#
# The value is a write-only attribute: it is sent to Azure but never stored in Terraform state or plan.
# Every secret gets an expiry date (Key Vault guardrail: "secrets should have an expiration date").
resource "azapi_resource" "this" {
  type      = "Microsoft.KeyVault/vaults/secrets@2023-07-01"
  name      = var.name
  parent_id = var.key_vault_id

  body = {
    properties = {
      contentType = var.content_type
      attributes = {
        enabled = true
        exp     = provider::time::rfc3339_parse(var.expiration_date).unix
      }
    }
  }

  sensitive_body = {
    properties = {
      value = var.value
    }
  }

  # Bump value_version to push a new value (write-only values are not compared).
  sensitive_body_version = {
    "properties.value" = tostring(var.value_version)
  }

  tags = var.tags

  response_export_values = ["properties.secretUri", "properties.secretUriWithVersion"]
}
