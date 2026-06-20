#################################################################################
# observability.tf - Shared logging and diagnostics resources
#################################################################################

resource "azurerm_log_analytics_workspace" "main" {
  name                = "${local.identifier}-law"
  location            = azurerm_resource_group.private_rg.location
  resource_group_name = azurerm_resource_group.private_rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}