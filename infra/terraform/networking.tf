# networking.tf - Private networking foundation

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

resource "random_string" "naming" {
  special = false
  upper   = false
  length  = 5
}

resource "random_string" "alpha_prefix" {
  special = false
  upper   = false
  length  = 1
  lower   = true
  numeric = false
}

locals {
  identifier = "${random_string.alpha_prefix.result}${random_string.naming.result}"

  rg_name = coalesce(var.resource_group_name, "${var.name_prefix}-${local.identifier}")

  tags = merge(
    {
      Environment = "PrivateNetworking"
      ManagedBy   = "Terraform"
      OwnerObject = data.azurerm_client_config.current.object_id
      Workload    = "cadence"
    },
    var.tags
  )
}

resource "azurerm_resource_group" "private_rg" {
  name     = local.rg_name
  location = var.region
  tags     = local.tags
}

resource "azurerm_virtual_network" "private_vnet" {
  name                = "${var.name_prefix}-${local.identifier}-vnet"
  location            = azurerm_resource_group.private_rg.location
  resource_group_name = azurerm_resource_group.private_rg.name
  address_space       = var.vnet_address_space
  tags                = local.tags
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "private-endpoints"
  resource_group_name  = azurerm_resource_group.private_rg.name
  virtual_network_name = azurerm_virtual_network.private_vnet.name
  address_prefixes     = [var.private_endpoints_subnet_cidr]

  private_endpoint_network_policies = "Disabled"
}

resource "azurerm_subnet" "container_apps" {
  name                 = "container-apps"
  resource_group_name  = azurerm_resource_group.private_rg.name
  virtual_network_name = azurerm_virtual_network.private_vnet.name
  address_prefixes     = [var.container_apps_subnet_cidr]

  delegation {
    name = "Microsoft.App.environments"

    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# Private DNS zones for all private endpoint-enabled services.
# Using a for_each so new zones can be added by extending the set only.
locals {
  private_dns_zones = toset([
    "privatelink.azurecr.io",
    "privatelink.vaultcore.azure.net",
  ])
}

resource "azurerm_private_dns_zone" "this" {
  for_each            = local.private_dns_zones
  name                = each.key
  resource_group_name = azurerm_resource_group.private_rg.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each              = local.private_dns_zones
  name                  = "${replace(each.key, ".", "-")}-link"
  resource_group_name   = azurerm_resource_group.private_rg.name
  private_dns_zone_name = azurerm_private_dns_zone.this[each.key].name
  virtual_network_id    = azurerm_virtual_network.private_vnet.id
  registration_enabled  = false
  tags                  = local.tags
}

# Dedicated subnet for the ACR agent pool (private ACR Tasks execution).
# ACR agent pools require a delegated subnet that is not shared with other resources.
resource "azurerm_subnet" "acr_agent_pool" {
  name                 = "acr-agent-pool"
  resource_group_name  = azurerm_resource_group.private_rg.name
  virtual_network_name = azurerm_virtual_network.private_vnet.name
  address_prefixes     = [var.acr_agent_pool_subnet_cidr]

  delegation {
    name = "acr-agent-pool-delegation"

    service_delegation {
      name    = "Microsoft.ContainerInstance/containerGroups"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "time_sleep" "wait_for_network_ready" {
  create_duration = "30s"

  depends_on = [
    azurerm_private_dns_zone_virtual_network_link.this,
    azurerm_subnet.acr_agent_pool,
    azurerm_subnet.private_endpoints,
    azurerm_subnet.container_apps
  ]
}
