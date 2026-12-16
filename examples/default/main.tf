# The smallest configuration: no public access and no private endpoint, so nothing can reach the store
# until you add one or the other. Developer tier, so it costs little and can be deleted completely.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.12.0, < 6.0.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  features {}
}

# Store names are unique across Azure
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

resource "azurerm_resource_group" "example" {
  name     = "rg-appconfig-default-${random_string.suffix.result}"
  location = "uksouth"
}

module "appconfig" {
  source = "../../"

  name                = "appcs-default-${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.example.name
  location            = azurerm_resource_group.example.location
  sku                 = "developer"
}

output "endpoint" {
  description = "Address of the example store."
  value       = module.appconfig.endpoint
}
