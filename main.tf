locals {
  # Free and Developer stores have no soft delete or purge protection, so neither setting is sent for them
  recoverable = contains(["standard", "premium"], var.sku)
}

resource "azurerm_app_configuration" "this" {
  #checkov:skip=CKV_AZURE_185:Public access is off unless the caller turns it on, and Entra roles are still needed
  #checkov:skip=CKV_AZURE_186:Microsoft's keys encrypt the data. A customer-managed key needs a vault that outlives the store
  #checkov:skip=CKV_AZURE_187:Purge protection is on by default where the tier has it. Free and Developer don't
  #checkov:skip=CKV_AZURE_188:The caller chooses the tier. The default is standard
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  sku = var.sku

  # Entra roles are the only way in: no access keys or connection strings
  local_auth_enabled = false

  # App Configuration has no IP firewall: public access is open to everyone or off
  public_network_access = var.public_network_access_enabled ? "Enabled" : "Disabled"

  purge_protection_enabled   = local.recoverable ? coalesce(var.purge_protection_enabled, true) : null
  soft_delete_retention_days = local.recoverable ? coalesce(var.soft_delete_retention_days, 7) : null
}

resource "azurerm_role_assignment" "this" {
  for_each = var.role_assignments

  scope                = azurerm_app_configuration.this.id
  role_definition_name = each.value.role
  principal_id         = each.value.principal_id
  principal_type       = each.value.principal_type
}

resource "azurerm_private_endpoint" "this" {
  count = var.private_endpoint == null ? 0 : 1

  name                = var.private_endpoint.name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint.subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = var.private_endpoint.name
    private_connection_resource_id = azurerm_app_configuration.this.id
    subresource_names              = ["configurationStores"]
    is_manual_connection           = false
  }

  dynamic "ip_configuration" {
    for_each = var.private_endpoint.private_ip_address == null ? [] : [var.private_endpoint.private_ip_address]

    content {
      name               = "default"
      private_ip_address = ip_configuration.value
      subresource_name   = "configurationStores"
      member_name        = "configurationStores"
    }
  }

  dynamic "private_dns_zone_group" {
    for_each = length(var.private_endpoint.private_dns_zone_ids) > 0 ? [1] : []

    content {
      name                 = "default"
      private_dns_zone_ids = var.private_endpoint.private_dns_zone_ids
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  count = var.diagnostic_settings == null ? 0 : 1

  name                       = var.diagnostic_settings.name
  target_resource_id         = azurerm_app_configuration.this.id
  log_analytics_workspace_id = var.diagnostic_settings.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = toset(["HttpRequest", "Audit"])

    content {
      category = enabled_log.value
    }
  }
}
