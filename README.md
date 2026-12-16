# idp-module-appconfig

A reusable Terraform module that creates an Azure App Configuration store, with secure defaults. It
is part of the IDP self-service platform, and works on its own too.

It creates the store and, if you ask for them, a private endpoint, role assignments and logging. It
doesn't create keys, values or feature flags: those are data, which the store's users manage
themselves.

## Defaults

| Setting | Default | Can you change it? |
|---|---|---|
| Sign-in | Entra roles only. Access keys and connection strings don't work | No |
| Public network access | Off | Yes, with `public_network_access_enabled`, but for everyone: App Configuration has no IP firewall |
| Tier | Standard | Yes, with `sku`: free, developer, standard or premium |
| Soft delete | 7 days, on Standard and Premium | Yes, 1-7 days |
| Purge protection | On, on Standard and Premium | Yes, but once on it can't be turned off |

## Choosing a tier

| Tier | Private endpoint | Soft delete and purge protection | SLA |
|---|---|---|---|
| free | No | No | None |
| developer | One | No | None |
| standard | Up to 10 | Yes | 99.95% |
| premium | Up to 40 | Yes | 99.99% |

On free and developer a deleted store is gone at once, with every key, value and feature flag in it.
The module refuses `soft_delete_retention_days` and `purge_protection_enabled` for those tiers, rather
than letting Azure ignore them, and refuses a private endpoint on free. See
[App Configuration pricing](https://azure.microsoft.com/pricing/details/app-configuration/).

## Usage

```hcl
module "appconfig" {
  source = "git::https://github.com/uncle-sola/idp-module-appconfig.git?ref=v1.0.0"

  name                = "dev-idp-uks-cfg-payments"
  resource_group_name = "dev-idp-uks-rg-payments"
  location            = "uksouth"
  sku                 = "developer"

  private_endpoint = {
    name                 = "dev-idp-uks-pep-payments-cfg"
    subnet_id            = var.subnet_id
    private_dns_zone_ids = [var.appconfig_dns_zone_id]
  }

  role_assignments = {
    payments_team = {
      role           = "App Configuration Data Owner"
      principal_id   = var.payments_group_object_id
      principal_type = "Group"
    }
  }
}
```

Pin `ref` to a release. See [examples/default](examples/default) for the smallest configuration and
[examples/complete](examples/complete) for every feature.

### Good to know

- **Terraform reads the access keys.** The azurerm provider asks Azure for the store's keys every time
  it reads the store, and fails if it is refused. So whoever runs a plan, even a read-only one, needs
  `Microsoft.AppConfiguration/configurationStores/ListKeys/action` as well as Reader. The keys don't
  work, because local sign-in is off, but they are saved in the Terraform state.
- **Permissions:** whoever runs Terraform needs to create stores in the resource group, and to assign
  roles if you use `role_assignments`. Creating a store doesn't give them access to its data.
- **Connecting privately:** use the store's normal address (`endpoint`). It resolves to the private
  endpoint wherever the `privatelink.azconfig.io` zone is linked.
- **Names are global:** a plan can't tell that someone else is using a name. The apply fails if so. On
  Standard and Premium, a deleted store's name can't be reused until its soft delete period ends.
- **Tools must sign in with Entra.** With the Azure CLI, add `--auth-mode login`.

## Running it locally

`scripts/tf.sh` runs the examples and tests with your own `az login`:

```bash
./scripts/tf.sh validate                  # formatting, the module and both examples
./scripts/tf.sh test                      # plan tests, no Azure needed
EXAMPLE=complete ./scripts/tf.sh plan     # plan an example
EXAMPLE=complete ./scripts/tf.sh apply    # shows the saved plan and asks first
EXAMPLE=complete ./scripts/tf.sh destroy-non-protected   # keep the store, destroy the rest
EXAMPLE=complete ./scripts/tf.sh destroy                 # destroy everything, data included
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for how to change the module and how releases work.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.12.0, < 6.0.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.12.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [azurerm_app_configuration.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/app_configuration) | resource |
| [azurerm_monitor_diagnostic_setting.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
| [azurerm_private_endpoint.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |
| [azurerm_role_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_location"></a> [location](#input\_location) | Azure region, e.g. uksouth. | `string` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Name of the App Configuration store. Names are unique across the whole of Azure. | `string` | n/a | yes |
| <a name="input_resource_group_name"></a> [resource\_group\_name](#input\_resource\_group\_name) | Name of the existing resource group to create the store in. | `string` | n/a | yes |
| <a name="input_diagnostic_settings"></a> [diagnostic\_settings](#input\_diagnostic\_settings) | Where to send a log of every request and every change, or null for nowhere.<br/><br/>- `name` - name of the diagnostic setting.<br/>- `log_analytics_workspace_id` - workspace to send them to. | <pre>object({<br/>    name                       = string<br/>    log_analytics_workspace_id = string<br/>  })</pre> | `null` | no |
| <a name="input_private_endpoint"></a> [private\_endpoint](#input\_private\_endpoint) | Private endpoint for the store, or null for none. Not available on the free tier.<br/><br/>- `name` - name of the private endpoint.<br/>- `subnet_id` - subnet to create it in.<br/>- `private_dns_zone_ids` - privatelink.azconfig.io zones to register its address in.<br/>- `private_ip_address` - fixed address in the subnet, or null to let Azure choose. Changing it recreates the endpoint, not the store. If any endpoint in a subnet has a fixed address, give them all one, so that Azure can't choose an address you have reserved. | <pre>object({<br/>    name                 = string<br/>    subnet_id            = string<br/>    private_dns_zone_ids = optional(list(string), [])<br/>    private_ip_address   = optional(string)<br/>  })</pre> | `null` | no |
| <a name="input_public_network_access_enabled"></a> [public\_network\_access\_enabled](#input\_public\_network\_access\_enabled) | Whether the store can be reached from the internet, by anyone with a role on it. App Configuration has no IP firewall, so this can't be limited to some addresses. Leave it off and use private\_endpoint where you can. | `bool` | `false` | no |
| <a name="input_purge_protection_enabled"></a> [purge\_protection\_enabled](#input\_purge\_protection\_enabled) | Whether a deleted store is kept for the whole soft delete period, even from its owners. Once on, it can't be turned off. Standard and Premium only; null means on for those tiers. | `bool` | `null` | no |
| <a name="input_role_assignments"></a> [role\_assignments](#input\_role\_assignments) | Who can use the store's keys, values and feature flags. The map key is a name you choose and must not change later, because it identifies the assignment.<br/><br/>- `role` - App Configuration Data Reader or App Configuration Data Owner.<br/>- `principal_id` - object ID of the user, group or service principal in Entra ID.<br/>- `principal_type` - User, Group or ServicePrincipal. | <pre>map(object({<br/>    role           = string<br/>    principal_id   = string<br/>    principal_type = string<br/>  }))</pre> | `{}` | no |
| <a name="input_sku"></a> [sku](#input\_sku) | Tier: free, developer, standard or premium. Free can't have a private endpoint. Free and Developer have no soft delete, purge protection or SLA, so a deleted store can't be recovered. | `string` | `"standard"` | no |
| <a name="input_soft_delete_retention_days"></a> [soft\_delete\_retention\_days](#input\_soft\_delete\_retention\_days) | Days a deleted store can be recovered for (1-7). Standard and Premium only; null means 7 for those tiers. Its name can't be reused in that time. | `number` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags for every resource the module creates. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_endpoint"></a> [endpoint](#output\_endpoint) | Address applications use to reach the store, e.g. https://example.azconfig.io. |
| <a name="output_id"></a> [id](#output\_id) | Resource ID of the App Configuration store. |
| <a name="output_name"></a> [name](#output\_name) | Name of the App Configuration store. |
| <a name="output_private_ip_address"></a> [private\_ip\_address](#output\_private\_ip\_address) | Private endpoint's IP address, or null if there is no private endpoint. |
<!-- END_TF_DOCS -->
