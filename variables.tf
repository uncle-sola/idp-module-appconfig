# ---------- Required ----------

variable "name" {
  description = "Name of the App Configuration store. Names are unique across the whole of Azure."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9](-?[a-z0-9])+$", var.name)) && length(var.name) >= 5 && length(var.name) <= 50
    error_message = "name must be 5-50 characters: lower-case letters, digits and single hyphens, starting and ending with a letter or digit."
  }
}

variable "resource_group_name" {
  description = "Name of the existing resource group to create the store in."
  type        = string
  nullable    = false
}

variable "location" {
  description = "Azure region, e.g. uksouth."
  type        = string
  nullable    = false
}

# ---------- Store settings ----------

variable "sku" {
  description = "Tier: free, developer, standard or premium. Free can't have a private endpoint. Free and Developer have no soft delete, purge protection or SLA, so a deleted store can't be recovered."
  type        = string
  default     = "standard"
  nullable    = false

  validation {
    condition     = contains(["free", "developer", "standard", "premium"], var.sku)
    error_message = "sku must be free, developer, standard or premium."
  }
}

variable "purge_protection_enabled" {
  description = "Whether a deleted store is kept for the whole soft delete period, even from its owners. Once on, it can't be turned off. Standard and Premium only; null means on for those tiers."
  type        = bool
  default     = null

  validation {
    condition     = var.purge_protection_enabled == null || contains(["standard", "premium"], var.sku)
    error_message = "purge_protection_enabled only applies to the standard and premium tiers. Leave it out for free and developer."
  }
}

variable "soft_delete_retention_days" {
  description = "Days a deleted store can be recovered for (1-7). Standard and Premium only; null means 7 for those tiers. Its name can't be reused in that time."
  type        = number
  default     = null

  validation {
    condition = var.soft_delete_retention_days == null || (
      try(var.soft_delete_retention_days >= 1 && var.soft_delete_retention_days <= 7 && floor(var.soft_delete_retention_days) == var.soft_delete_retention_days, false)
    )
    error_message = "soft_delete_retention_days must be a whole number from 1 to 7."
  }

  validation {
    condition     = var.soft_delete_retention_days == null || contains(["standard", "premium"], var.sku)
    error_message = "soft_delete_retention_days only applies to the standard and premium tiers. Leave it out for free and developer."
  }
}

variable "tags" {
  description = "Tags for every resource the module creates."
  type        = map(string)
  default     = {}
}

# ---------- Network ----------

variable "public_network_access_enabled" {
  description = "Whether the store can be reached from the internet, by anyone with a role on it. App Configuration has no IP firewall, so this can't be limited to some addresses. Leave it off and use private_endpoint where you can."
  type        = bool
  default     = false
  nullable    = false
}

variable "private_endpoint" {
  description = <<-EOT
    Private endpoint for the store, or null for none. Not available on the free tier.

    - `name` - name of the private endpoint.
    - `subnet_id` - subnet to create it in.
    - `private_dns_zone_ids` - privatelink.azconfig.io zones to register its address in.
    - `private_ip_address` - fixed address in the subnet, or null to let Azure choose. Changing it recreates the endpoint, not the store. If any endpoint in a subnet has a fixed address, give them all one, so that Azure can't choose an address you have reserved.
  EOT
  type = object({
    name                 = string
    subnet_id            = string
    private_dns_zone_ids = optional(list(string), [])
    private_ip_address   = optional(string)
  })
  default = null

  validation {
    condition     = try(var.private_endpoint.private_ip_address, null) == null || can(cidrnetmask("${var.private_endpoint.private_ip_address}/32"))
    error_message = "private_endpoint.private_ip_address must be an IPv4 address, e.g. 10.0.1.4."
  }

  validation {
    condition     = var.private_endpoint == null || var.sku != "free"
    error_message = "The free tier can't have a private endpoint. Use developer or above."
  }
}

# ---------- Access ----------

variable "role_assignments" {
  description = <<-EOT
    Who can use the store's keys, values and feature flags. The map key is a name you choose and must not change later, because it identifies the assignment.

    - `role` - App Configuration Data Reader or App Configuration Data Owner.
    - `principal_id` - object ID of the user, group or service principal in Entra ID.
    - `principal_type` - User, Group or ServicePrincipal.
  EOT
  type = map(object({
    role           = string
    principal_id   = string
    principal_type = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for assignment in values(var.role_assignments) : contains(["App Configuration Data Reader", "App Configuration Data Owner"], assignment.role)])
    error_message = "role must be App Configuration Data Reader or App Configuration Data Owner."
  }

  validation {
    condition = alltrue([
      for assignment in values(var.role_assignments) :
      can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", assignment.principal_id))
    ])
    error_message = "principal_id must be an Entra object ID (a GUID)."
  }

  validation {
    condition     = alltrue([for assignment in values(var.role_assignments) : contains(["User", "Group", "ServicePrincipal"], assignment.principal_type)])
    error_message = "principal_type must be User, Group or ServicePrincipal."
  }
}

# ---------- Logging ----------

variable "diagnostic_settings" {
  description = <<-EOT
    Where to send a log of every request and every change, or null for nowhere.

    - `name` - name of the diagnostic setting.
    - `log_analytics_workspace_id` - workspace to send them to.
  EOT
  type = object({
    name                       = string
    log_analytics_workspace_id = string
  })
  default = null
}
