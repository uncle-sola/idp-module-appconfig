output "id" {
  description = "Resource ID of the App Configuration store."
  value       = azurerm_app_configuration.this.id
}

output "name" {
  description = "Name of the App Configuration store."
  value       = azurerm_app_configuration.this.name
}

output "endpoint" {
  description = "Address applications use to reach the store, e.g. https://example.azconfig.io."
  value       = azurerm_app_configuration.this.endpoint
}

output "private_ip_address" {
  description = "Private endpoint's IP address, or null if there is no private endpoint."
  value       = one(azurerm_private_endpoint.this[*].private_service_connection[0].private_ip_address)
}
