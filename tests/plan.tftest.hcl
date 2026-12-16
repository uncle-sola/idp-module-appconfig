# Plan tests: what the module would create, and which inputs it refuses. The provider is mocked, so
# they need no Azure access and create nothing.

mock_provider "azurerm" {}

variables {
  name                = "appcs-plan-test"
  resource_group_name = "rg-plan-test"
  location            = "uksouth"
}

# ---------- Defaults ----------

run "defaults_are_secure" {
  command = plan

  assert {
    condition     = !azurerm_app_configuration.this.local_auth_enabled
    error_message = "Entra roles must be the only way in: no access keys."
  }
  assert {
    condition     = azurerm_app_configuration.this.public_network_access == "Disabled"
    error_message = "Public access must be off by default."
  }
  assert {
    condition     = azurerm_app_configuration.this.sku == "standard"
    error_message = "The default tier must be standard, the cheapest with soft delete and an SLA."
  }
  assert {
    condition     = azurerm_app_configuration.this.purge_protection_enabled && azurerm_app_configuration.this.soft_delete_retention_days == 7
    error_message = "A deleted store must be kept for 7 days, with purge protection, by default."
  }
}

run "defaults_create_only_the_store" {
  command = plan

  assert {
    condition     = length(azurerm_private_endpoint.this) == 0 && length(azurerm_role_assignment.this) == 0 && length(azurerm_monitor_diagnostic_setting.this) == 0
    error_message = "The private endpoint, role assignments and diagnostic setting must be optional."
  }
}

# ---------- Overrides ----------

run "recovery_settings_can_be_overridden" {
  command = plan

  variables {
    sku                        = "premium"
    purge_protection_enabled   = false
    soft_delete_retention_days = 1
  }

  assert {
    condition     = azurerm_app_configuration.this.sku == "premium" && !azurerm_app_configuration.this.purge_protection_enabled && azurerm_app_configuration.this.soft_delete_retention_days == 1
    error_message = "The tier, purge protection and retention must follow the inputs."
  }
}

run "developer_tier_sends_no_recovery_settings" {
  command = plan

  variables {
    sku = "developer"
  }

  assert {
    condition     = azurerm_app_configuration.this.sku == "developer"
    error_message = "The tier must follow the input."
  }
  assert {
    condition     = azurerm_app_configuration.this.purge_protection_enabled == null && azurerm_app_configuration.this.soft_delete_retention_days == null
    error_message = "Developer has no soft delete or purge protection, so neither may be set."
  }
  assert {
    condition     = !azurerm_app_configuration.this.local_auth_enabled && azurerm_app_configuration.this.public_network_access == "Disabled"
    error_message = "The secure defaults must not depend on the tier."
  }
}

run "public_access_can_be_turned_on" {
  command = plan

  variables {
    public_network_access_enabled = true
  }

  assert {
    condition     = azurerm_app_configuration.this.public_network_access == "Enabled"
    error_message = "Public access must follow the input."
  }
  assert {
    condition     = !azurerm_app_configuration.this.local_auth_enabled
    error_message = "Access keys must stay off when public access is on."
  }
}

run "private_endpoint_is_created" {
  command = plan

  variables {
    sku = "developer"
    private_endpoint = {
      name                 = "pep-plan-test"
      subnet_id            = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
      private_dns_zone_ids = ["/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/privatelink.azconfig.io"]
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this[0].private_service_connection[0].subresource_names == tolist(["configurationStores"])
    error_message = "The endpoint must connect to the store."
  }
  assert {
    condition     = !azurerm_private_endpoint.this[0].private_service_connection[0].is_manual_connection
    error_message = "The connection must be approved automatically."
  }
  assert {
    condition     = length(azurerm_private_endpoint.this[0].private_dns_zone_group) == 1
    error_message = "The endpoint's address must be registered in the DNS zone."
  }
  assert {
    condition     = azurerm_app_configuration.this.public_network_access == "Disabled"
    error_message = "A private endpoint must not turn public access on."
  }
}

run "private_endpoint_without_dns" {
  command = plan

  variables {
    private_endpoint = {
      name      = "pep-plan-test"
      subnet_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
    }
  }

  assert {
    condition     = length(azurerm_private_endpoint.this[0].private_dns_zone_group) == 0
    error_message = "There must be no DNS zone group without a zone."
  }
  assert {
    condition     = length(azurerm_private_endpoint.this[0].ip_configuration) == 0
    error_message = "Callers who set no address must let Azure choose one."
  }
}

run "the_private_address_can_be_fixed" {
  command = plan

  variables {
    private_endpoint = {
      name               = "pep-plan-test"
      subnet_id          = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
      private_ip_address = "10.0.1.4"
    }
  }

  assert {
    condition = (
      one(azurerm_private_endpoint.this[0].ip_configuration).private_ip_address == "10.0.1.4" &&
      one(azurerm_private_endpoint.this[0].ip_configuration).subresource_name == "configurationStores" &&
      one(azurerm_private_endpoint.this[0].ip_configuration).member_name == "configurationStores"
    )
    error_message = "The endpoint must use the address it was given, for the store."
  }
}

run "roles_and_logging_are_created" {
  command = plan

  variables {
    role_assignments = {
      owner = {
        role           = "App Configuration Data Owner"
        principal_id   = "22222222-2222-2222-2222-222222222222"
        principal_type = "User"
      }
      app = {
        role           = "App Configuration Data Reader"
        principal_id   = "33333333-3333-3333-3333-333333333333"
        principal_type = "ServicePrincipal"
      }
    }
    diagnostic_settings = {
      name                       = "logs"
      log_analytics_workspace_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
    }
  }

  assert {
    condition     = azurerm_role_assignment.this["owner"].role_definition_name == "App Configuration Data Owner" && azurerm_role_assignment.this["app"].principal_type == "ServicePrincipal"
    error_message = "Each role assignment must use its own role and principal."
  }
  assert {
    condition     = toset([for log in azurerm_monitor_diagnostic_setting.this[0].enabled_log : log.category]) == toset(["HttpRequest", "Audit"])
    error_message = "Requests and changes must both be logged."
  }
}

# ---------- Refused inputs ----------

run "refuses_a_name_under_5_characters" {
  command = plan
  variables {
    name = "appc"
  }
  expect_failures = [var.name]
}

run "refuses_a_name_over_50_characters" {
  command = plan
  variables {
    name = "a${join("", [for i in range(50) : "b"])}"
  }
  expect_failures = [var.name]
}

run "refuses_capitals_in_the_name" {
  command = plan
  variables {
    name = "AppCs-Plan"
  }
  expect_failures = [var.name]
}

run "refuses_double_hyphens_in_the_name" {
  command = plan
  variables {
    name = "appcs--plan"
  }
  expect_failures = [var.name]
}

run "refuses_a_name_ending_in_a_hyphen" {
  command = plan
  variables {
    name = "appcs-plan-"
  }
  expect_failures = [var.name]
}

run "refuses_an_unknown_tier" {
  command = plan
  variables {
    sku = "basic"
  }
  expect_failures = [var.sku]
}

run "refuses_retention_over_7_days" {
  command = plan
  variables {
    soft_delete_retention_days = 8
  }
  expect_failures = [var.soft_delete_retention_days]
}

run "refuses_no_retention" {
  command = plan
  variables {
    soft_delete_retention_days = 0
  }
  expect_failures = [var.soft_delete_retention_days]
}

run "refuses_retention_on_the_developer_tier" {
  command = plan
  variables {
    sku                        = "developer"
    soft_delete_retention_days = 7
  }
  expect_failures = [var.soft_delete_retention_days]
}

run "refuses_purge_protection_on_the_developer_tier" {
  command = plan
  variables {
    sku                      = "developer"
    purge_protection_enabled = true
  }
  expect_failures = [var.purge_protection_enabled]
}

run "refuses_a_private_endpoint_on_the_free_tier" {
  command = plan
  variables {
    sku = "free"
    private_endpoint = {
      name      = "pep-plan-test"
      subnet_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "refuses_a_malformed_private_address" {
  command = plan
  variables {
    private_endpoint = {
      name               = "pep-plan-test"
      subnet_id          = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
      private_ip_address = "10.0.1"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "refuses_the_contributor_role" {
  command = plan
  variables {
    role_assignments = {
      team = {
        role           = "Contributor"
        principal_id   = "22222222-2222-2222-2222-222222222222"
        principal_type = "Group"
      }
    }
  }
  expect_failures = [var.role_assignments]
}

run "refuses_a_principal_that_is_not_an_object_id" {
  command = plan
  variables {
    role_assignments = {
      team = {
        role           = "App Configuration Data Reader"
        principal_id   = "payments-team"
        principal_type = "Group"
      }
    }
  }
  expect_failures = [var.role_assignments]
}

run "refuses_an_unknown_principal_type" {
  command = plan
  variables {
    role_assignments = {
      team = {
        role           = "App Configuration Data Reader"
        principal_id   = "22222222-2222-2222-2222-222222222222"
        principal_type = "Device"
      }
    }
  }
  expect_failures = [var.role_assignments]
}
