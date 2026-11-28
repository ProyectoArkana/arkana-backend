output "api_url" {
  description = "URL pública del API Gateway. Pégala en ArkanaMobile/src/api/config.ts (CLOUD_URL)."
  value       = "https://${azurerm_container_app.api.ingress[0].fqdn}"
}

output "health_url" {
  value = "https://${azurerm_container_app.api.ingress[0].fqdn}/health"
}

output "resource_group" {
  value = azurerm_resource_group.rg.name
}

output "acr_name" {
  value = azurerm_container_registry.acr.name
}

output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}

output "postgres_host" {
  value = azurerm_postgresql_flexible_server.db.fqdn
}

output "postgres_password" {
  description = "Contraseña de arkana_admin (terraform output -raw postgres_password)."
  value       = random_password.db.result
  sensitive   = true
}
