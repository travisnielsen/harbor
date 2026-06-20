#################################################################################
# DevOps Services
#################################################################################

module "container_registry" {
  source                        = "Azure/avm-res-containerregistry-registry/azurerm"
  name                          = replace("${local.identifier}acr", "-", "")
  resource_group_name           = azurerm_resource_group.private_rg.name
  location                      = azurerm_resource_group.private_rg.location
  sku                           = "Premium"
  zone_redundancy_enabled       = false
  public_network_access_enabled = !local.acr_is_private
  network_rule_bypass_option    = "AzureServices"
  admin_enabled                 = false
  tags                          = local.tags

  diagnostic_settings = {
    to_law = {
      name                  = "to-law"
      workspace_resource_id = azurerm_log_analytics_workspace.main.id
    }
  }

  private_endpoints = {
    acr = {
      subnet_resource_id            = azurerm_subnet.private_endpoints.id
      private_dns_zone_resource_ids = [azurerm_private_dns_zone.this["privatelink.azurecr.io"].id]
    }
  }

  depends_on = [time_sleep.wait_for_network_ready]
}

# Dedicated ACR agent pool for private build scenarios (ACR Tasks with private endpoints).
# ACR agent pools require a delegated subnet and cannot share the same subnet with other resources, which is why this is a separate resource.
resource "azurerm_container_registry_agent_pool" "acr_tasks" {
  count = local.acr_is_private ? 1 : 0

  name                      = "${local.identifier}pool"
  container_registry_name   = element(reverse(split("/", module.container_registry.resource_id)), 0)
  resource_group_name       = azurerm_resource_group.private_rg.name
  location                  = azurerm_resource_group.private_rg.location
  tier                      = "S2"
  instance_count            = 2
  virtual_network_subnet_id = azurerm_subnet.acr_agent_pool.id
  tags                      = local.tags

  depends_on = [
    module.container_registry,
    time_sleep.wait_for_network_ready
  ]
}

# Github Actions runner as a Container Apps job with a federated identity for authentication and secure access to ACR and Key Vault.
resource "azapi_resource" "gh_runner_job" {
  type      = "Microsoft.App/jobs@2024-03-01"
  name      = var.github_runner_job_name
  parent_id = azurerm_resource_group.private_rg.id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.gh_runner.id]
  }

  body = {
    location = azurerm_resource_group.private_rg.location
    properties = {
      environmentId = module.container_app_environment.resource_id

      configuration = {
        triggerType    = "Event"
        replicaTimeout = 3600

        registries = [
          {
            server   = module.container_registry.resource.login_server
            identity = azurerm_user_assigned_identity.gh_runner.id
          }
        ]

        secrets = [
          {
            name = "github-app-private-key"
            # Prefer Key Vault reference to avoid plain value in IaC inputs.
            keyVaultUrl = module.key_vault.secrets["github_app_private_key"].versionless_id
            identity    = azurerm_user_assigned_identity.gh_runner.id
          }
        ]

        eventTriggerConfig = {
          replicaCompletionCount = 1
          scale = {
            minExecutions   = 0
            maxExecutions   = 5
            pollingInterval = 30
            rules = [
              {
                name = "github-runner"
                type = "github-runner"
                metadata = {
                  githubAPIURL              = "https://api.github.com"
                  owner                     = var.github_owner
                  runnerScope               = "repo"
                  repos                     = var.github_repo
                  labels                    = "self-hosted,linux,x64,cadence-private"
                  targetWorkflowQueueLength = "1"
                  applicationID             = var.github_app_id
                  installationID            = var.github_app_installation_id
                  enableEtags               = "true"
                }
                auth = [
                  {
                    secretRef        = "github-app-private-key"
                    triggerParameter = "appKey"
                  }
                ]
              }
            ]
          }
        }
      }

      template = {
        containers = [
          {
            name  = "runner"
            image = "${module.container_registry.resource.login_server}/cadence-gh-runner:${var.runner_image_tag}"
            resources = {
              cpu    = 2.0
              memory = "4Gi"
            }
            env = [
              { name = "GH_APP_ID", value = var.github_app_id },
              { name = "GH_APP_INSTALLATION_ID", value = var.github_app_installation_id },
              { name = "GH_APP_PRIVATE_KEY", secretRef = "github-app-private-key" },
              { name = "GH_URL", value = "https://github.com/${var.github_owner}/${var.github_repo}" },
              { name = "REGISTRATION_TOKEN_API_URL", value = "https://api.github.com/repos/${var.github_owner}/${var.github_repo}/actions/runners/registration-token" },
              { name = "RUNNER_LABELS", value = "self-hosted,linux,x64,cadence-private" }
            ]
          }
        ]
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.gh_runner_acr_pull
  ]
}