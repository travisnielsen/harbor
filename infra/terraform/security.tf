#################################################################################
# security.tf - RBAC and other security-related resources
#################################################################################

# Azure Key Vault for secrets management
module "key_vault" {
  source  = "Azure/avm-res-keyvault-vault/azurerm"
  version = "~> 0.10"

  name                = "${local.identifier}kv"
  resource_group_name = azurerm_resource_group.private_rg.name
  location            = azurerm_resource_group.private_rg.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"
  tags                = local.tags

  # Deny all public/internet traffic — access is exclusively via private endpoint.
  public_network_access_enabled = false

  network_acls = {
    bypass         = "None"
    default_action = "Deny"
  }

  purge_protection_enabled   = true
  soft_delete_retention_days = 90

  secrets = var.github_app_private_key_secret_value != "" ? {
    github_app_private_key = {
      name = "github-app-private-key"
    }
  } : {}

  secrets_value = var.github_app_private_key_secret_value != "" ? {
    github_app_private_key = var.github_app_private_key_secret_value
  } : null

  private_endpoints = {
    kv = {
      subnet_resource_id            = azurerm_subnet.private_endpoints.id
      private_dns_zone_resource_ids = [azurerm_private_dns_zone.this["privatelink.vaultcore.azure.net"].id]
    }
  }

  diagnostic_settings = {
    to_law = {
      name                  = "to-law"
      workspace_resource_id = azurerm_log_analytics_workspace.main.id
    }
  }
}


resource "azurerm_user_assigned_identity" "api_identity" {
  name                = "${local.identifier}-api-id"
  location            = azurerm_resource_group.private_rg.location
  resource_group_name = azurerm_resource_group.private_rg.name
}



# Dedicated user-assigned identity for the GitHub Actions runner, used for ACR pull and optionally for federated access to ACR push.
resource "azurerm_user_assigned_identity" "gh_runner" {
  name                = var.github_runner_identity_name
  location            = azurerm_resource_group.private_rg.location
  resource_group_name = azurerm_resource_group.private_rg.name
}

resource "azurerm_role_assignment" "github_federated_acr_push" {
  count = local.github_federated_principal_object_id != "" ? 1 : 0

  scope                = module.container_registry.resource_id
  role_definition_name = "AcrPush"
  principal_id         = local.github_federated_principal_object_id
}

resource "azurerm_role_assignment" "gh_runner_acr_pull" {
  scope                = module.container_registry.resource_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.gh_runner.principal_id
}

resource "azurerm_role_assignment" "api_identity_acr_pull" {
  scope                = module.container_registry.resource_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}