output "name" {
  value = azapi_resource.this.name
}

output "id" {
  value = azapi_resource.this.id
}

output "versionless_id" {
  description = "Secret URI without a version, so App Service always resolves the latest."
  value       = azapi_resource.this.output.properties.secretUri
}
