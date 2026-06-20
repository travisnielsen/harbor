# Enable GitHub Actions for Enterprise DevOps flows

This guide describes the steps to enable automated Continuous Integration and Continuous Deployment flows (CI/CD) using Github Actions for Azure workloads.

## 1. Confirm prerequisites

You need the following access and tools before starting.

| Area | Requirement |
| --- | --- |
| Azure | Permission to create app registrations or managed identities, create service principals, assign RBAC roles, deploy infrastructure, and configure any required data-plane access |
| GitHub | Admin access to the target repository's Actions settings, variables, secrets, and self-hosted runner settings if private runners are used |
| Local tools | Azure CLI (`az`), GitHub CLI (`gh`), Terraform if infrastructure is deployed with Terraform, PowerShell or bash depending on your scripts |
| Repository | GitHub Actions workflows that use `azure/login` with OIDC and include `permissions: id-token: write` |

Define these values up front:

| Placeholder | Description |
| --- | --- |
| `<subscription-id>` | Azure subscription ID |
| `<tenant-id>` | Microsoft Entra tenant ID |
| `<resource-group-name>` | Resource group containing the workload resources |
| `<github-owner>` | GitHub organization or user name |
| `<github-repo>` | GitHub repository name |
| `<branch-name>` | Deployment branch, usually `main` |
| `<workload-name>` | Short workload name used in resource names |
| `<environment-name>` | Environment name, such as `dev`, `test`, `prod`, or `sandbox` |

## 2. Decide the federated identity model

Use one of these identity patterns:

| Pattern | When to use |
| --- | --- |
| Entra app registration and service principal | Common default for GitHub Actions deployments across Azure resources |
| User-assigned managed identity with federated credential | Useful when you want the deployment identity represented as an Azure managed identity |

The workflow shape is the same for both: GitHub obtains an OIDC token, and `azure/login` exchanges that token for an Azure access token.

## 3. Create the federated Azure identity

For an app registration/service principal model:

```bash
az ad app create --display-name "github-actions-<workload-name>-<environment-name>"

APP_ID=$(az ad app list \
  --display-name "github-actions-<workload-name>-<environment-name>" \
  --query "[0].appId" \
  -o tsv)

az ad sp create --id "$APP_ID"
```

Get the service principal object ID:

```bash
SP_OBJECT_ID=$(az ad sp show --id "$APP_ID" --query id -o tsv)
echo "Client ID: $APP_ID"
echo "Service principal object ID: $SP_OBJECT_ID"
```

For a user-assigned managed identity model:

```bash
az identity create \
  --name "github-actions-<workload-name>-<environment-name>" \
  --resource-group "<resource-group-name>" \
  --location "<azure-region>"

APP_ID=$(az identity show \
  --name "github-actions-<workload-name>-<environment-name>" \
  --resource-group "<resource-group-name>" \
  --query clientId \
  -o tsv)

SP_OBJECT_ID=$(az identity show \
  --name "github-actions-<workload-name>-<environment-name>" \
  --resource-group "<resource-group-name>" \
  --query principalId \
  -o tsv)
```

## 4. Create the GitHub federated credential

For branch-based deployments, use this federated credential subject:

```text
repo:<github-owner>/<github-repo>:ref:refs/heads/<branch-name>
```

For app registration/service principal:

```bash
az ad app federated-credential create \
  --id "$APP_ID" \
  --parameters '{
    "name": "github-<branch-name>-branch",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:<github-owner>/<github-repo>:ref:refs/heads/<branch-name>",
    "audiences": ["api://AzureADTokenExchange"]
  }'
```

For user-assigned managed identity:

```bash
az identity federated-credential create \
  --name "github-<branch-name>-branch" \
  --identity-name "github-actions-<workload-name>-<environment-name>" \
  --resource-group "<resource-group-name>" \
  --issuer "https://token.actions.githubusercontent.com" \
  --subject "repo:<github-owner>/<github-repo>:ref:refs/heads/<branch-name>" \
  --audience "api://AzureADTokenExchange"
```

Common subject alternatives:

| Scenario | Subject |
| --- | --- |
| Branch deployment | `repo:<github-owner>/<github-repo>:ref:refs/heads/<branch-name>` |
| Tag deployment | `repo:<github-owner>/<github-repo>:ref:refs/tags/<tag-name>` |
| Pull request workflow | `repo:<github-owner>/<github-repo>:pull_request` |
| GitHub environment | `repo:<github-owner>/<github-repo>:environment:<environment-name>` |

Use the narrowest subject that matches your deployment model.

## 5. Assign Azure RBAC permissions

Grant the federated identity only the roles needed by the workflows. Prefer resource-specific scopes over subscription-wide scopes.

Typical examples:

| Deployment task | Example role | Example scope |
| --- | --- | --- |
| Deploy Azure resources | `Contributor` | Target resource group |
| Assign managed identities or RBAC during deployment | `User Access Administrator` | Target resource group |
| Push container images | `AcrPush` | Azure Container Registry |
| Deploy Container Apps | `Contributor` or `Container Apps Contributor` | Container App or resource group |
| Read/publish blobs | `Storage Blob Data Contributor` | Storage account or container |
| Deploy Static Web Apps | `Contributor` | Static Web App or resource group |
| Manage AI Search resources | `Search Service Contributor` | AI Search service |
| Read AI Search indexes | `Search Index Data Reader` | AI Search service |
| Manage SQL import/control-plane tasks | `SQL DB Contributor` | SQL server or database |
| Use Azure AI or Azure OpenAI | `Azure AI User`, `Azure AI Developer`, or `Cognitive Services OpenAI User` | AI Foundry or Azure OpenAI resource |

Example commands:

```bash
SCOPE="/subscriptions/<subscription-id>/resourceGroups/<resource-group-name>"

az role assignment create \
  --assignee "$APP_ID" \
  --role "Contributor" \
  --scope "$SCOPE"

az role assignment create \
  --assignee "$APP_ID" \
  --role "User Access Administrator" \
  --scope "$SCOPE"
```

For resource-specific scopes:

```bash
ACR_ID=$(az acr show \
  --name "<container-registry-name>" \
  --resource-group "<resource-group-name>" \
  --query id \
  -o tsv)

az role assignment create \
  --assignee "$APP_ID" \
  --role "AcrPush" \
  --scope "$ACR_ID"
```

## 6. Configure workload-specific data-plane prerequisites

Some services need more than ARM RBAC.

Examples:

| Service | Additional setup that may be required |
| --- | --- |
| Azure SQL | Configure Microsoft Entra admin; add the federated principal or a group containing it as an admin or database user; grant database roles such as `db_datareader` or `db_datawriter` |
| Storage with private networking | Run workflows from a runner with network access to private endpoints; grant data-plane roles such as `Storage Blob Data Contributor` |
| Azure AI Search | Ensure the federated identity can manage indexers, skillsets, data sources, and indexes; configure private links if storage is private |
| Azure Container Registry with public access disabled | Use a private runner and, if needed, a private ACR task agent pool |
| Key Vault | Grant RBAC roles or access policies for required secret/certificate operations |

If you use an Entra group for SQL administration, include both:

1. Human administrators who need break-glass or manual access.
2. The GitHub federated deployment principal.

## 7. Configure repository variables and secrets

In GitHub, go to:

```text
Settings -> Secrets and variables -> Actions
```

Add these repository variables:

| Variable | Description |
| --- | --- |
| `AZURE_CLIENT_ID` | Federated identity client ID |
| `AZURE_TENANT_ID` | Microsoft Entra tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Azure subscription ID |
| `AZURE_RESOURCE_GROUP` | Target resource group |
| `AZURE_LOCATION` | Azure region |

Add workload-specific variables as needed:

| Variable | Description |
| --- | --- |
| `AZURE_CONTAINER_REGISTRY` | ACR name without `.azurecr.io` |
| `AZURE_CONTAINER_APP_NAME` | Container App name |
| `AZURE_CONTAINER_APP_ENVIRONMENT` | Container Apps managed environment name |
| `AZURE_STATIC_WEB_APP_NAME` | Static Web App name |
| `AZURE_STORAGE_ACCOUNT` | Storage account name |
| `AZURE_SQL_SERVER_NAME` | SQL server name without `.database.windows.net` |
| `AZURE_SQL_DATABASE_NAME` | SQL database name |
| `AZURE_SEARCH_SERVICE_NAME` | AI Search service name |
| `AZURE_AI_PROJECT_ENDPOINT` | Azure AI Foundry project endpoint |
| `NEXT_PUBLIC_API_URL` | Public backend URL for frontend builds |

Use repository secrets only for values that are actually secret. OIDC values such as client ID, tenant ID, and subscription ID are commonly stored as variables rather than secrets.

## 8. Update GitHub Actions workflows for OIDC

Each job that logs into Azure with OIDC needs:

```yaml
permissions:
  id-token: write
  contents: read
```

Example workflow:

```yaml
name: Deploy

on:
  push:
    branches:
      - <branch-name>
  workflow_dispatch:

permissions:
  id-token: write
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Login to Azure
        uses: azure/login@v2.3.0
        with:
          client-id: ${{ vars.AZURE_CLIENT_ID }}
          tenant-id: ${{ vars.AZURE_TENANT_ID }}
          subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }}

      - name: Verify Azure context
        run: az account show
```

For self-hosted Azure managed identity login, use `auth-type: IDENTITY` only when the runner is hosted in Azure and has the managed identity attached:

```yaml
- name: Login to Azure with managed identity
  uses: azure/login@v2.3.0
  with:
    auth-type: IDENTITY
    client-id: ${{ vars.RUNNER_MANAGED_IDENTITY_CLIENT_ID }}
    tenant-id: ${{ vars.AZURE_TENANT_ID }}
    subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }}
```

Do not use managed identity login on untrusted self-hosted runners or public pull request workflows.

## 9. Configure private or self-hosted runners if needed

Use GitHub-hosted runners when your deployment targets are publicly reachable and your security model allows it.

Use private self-hosted runners when:

| Requirement | Reason |
| --- | --- |
| Azure resources are behind private endpoints | GitHub-hosted runners cannot reach private network endpoints |
| ACR public network access is disabled | Builds/pushes may need private network access |
| SQL, storage, or search data-plane provisioning is private-only | Data seeding must run from inside the network |
| You need attached managed identity auth | Managed identity requires Azure-hosted runner infrastructure |

If private runners are ephemeral, use a GitHub App for runner registration/scaler authentication where possible.

Recommended GitHub App permissions for runner automation:

| Permission | Access |
| --- | --- |
| Actions | Read-only |
| Administration | Read and write |
| Metadata | Read-only |

Store the GitHub App values as:

| Type | Name |
| --- | --- |
| Variable | `GH_RUNNER_APP_ID` |
| Variable | `GH_RUNNER_INSTALLATION_ID` |
| Secret | `GH_RUNNER_APP_PRIVATE_KEY` |

Use a fine-grained PAT only as a fallback, and scope it to the minimum required repositories and permissions.

## 10. Deploy infrastructure

If your environment uses Terraform, include variables for the federated principal:

```terraform
github_federated_principal_object_id = "<service-principal-object-id>"
github_federated_principal_client_id = "<client-id>"
```

Then deploy:

```bash
cd infra/terraform
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out tfplan
terraform apply tfplan
```

After deployment, export Terraform outputs and map them to GitHub repository variables. If you automate this with `gh`, use commands like:

```bash
gh variable set AZURE_RESOURCE_GROUP --repo <github-owner>/<github-repo> --body "<resource-group-name>"
gh variable set AZURE_LOCATION --repo <github-owner>/<github-repo> --body "<azure-region>"
gh variable set AZURE_CLIENT_ID --repo <github-owner>/<github-repo> --body "$APP_ID"
gh variable set AZURE_TENANT_ID --repo <github-owner>/<github-repo> --body "<tenant-id>"
gh variable set AZURE_SUBSCRIPTION_ID --repo <github-owner>/<github-repo> --body "<subscription-id>"
```

## 11. Run one-time provisioning workflows

If your workload has one-time setup workflows, run them in this order:

1. Bootstrap private or self-hosted runners, if required.
2. Seed private storage, databases, search indexes, or AI assets.
3. Configure application identities and database users.
4. Validate that the deployment identity has all required control-plane and data-plane access.

Prefer workflow steps that fail fast with presence-only variable audits and preflight role checks. Do not print secret or sensitive values in logs.

## 12. Enable continuous deployment workflows

Typical workflow split:

| Workflow | Trigger | Purpose |
| --- | --- | --- |
| CI | Pull requests and pushes | Lint, test, type-check, build validation |
| API CD | Pushes to backend paths or manual dispatch | Build image, push to ACR, deploy API |
| Frontend CD | Pushes to frontend paths or manual dispatch | Build frontend, deploy web app |
| Data provisioning | Manual dispatch | Seed or update private data-plane resources |
| Scheduled evaluations or jobs | Cron and manual dispatch | Run recurring validation or operational jobs |

Example path triggers:

```yaml
on:
  push:
    branches:
      - <branch-name>
    paths:
      - "src/backend/**"
  workflow_dispatch:
```

## 13. Validate OIDC and deployment access

Start with a minimal workflow or manual dispatch that runs:

```bash
az account show
az group show --name "<resource-group-name>"
```

Then validate service-specific access:

```bash
az role assignment list \
  --assignee "$APP_ID" \
  --scope "/subscriptions/<subscription-id>/resourceGroups/<resource-group-name>" \
  --include-inherited \
  -o table
```

For container deployments:

```bash
az acr show --name "<container-registry-name>" --resource-group "<resource-group-name>"
az containerapp show --name "<container-app-name>" --resource-group "<resource-group-name>"
```

For storage data-plane access:

```bash
az storage container list \
  --account-name "<storage-account-name>" \
  --auth-mode login \
  -o table
```

For SQL access, acquire a database token and run a simple query from the same runner/network path used by GitHub Actions.

## 14. Troubleshooting checklist

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `azure/login` cannot get an OIDC token | Missing `permissions: id-token: write` | Add job or workflow permissions |
| Federated login fails with subject mismatch | Credential subject does not match branch, tag, PR, or environment | Update federated credential subject |
| Login succeeds but deployment fails | Missing RBAC role or wrong scope | Assign least-privilege role at correct resource scope |
| Storage or SQL commands fail from GitHub-hosted runner | Target uses private networking | Run from private self-hosted runner |
| Role assignment just added but workflow still fails | RBAC propagation delay | Wait and retry |
| SQL Entra auth fails | SQL Entra admin or database user not configured | Add admin group/user and database roles |
| ACR build fails with private ACR | Build agent lacks network access or agent pool config | Use private runner or private ACR task agent pool |
| GitHub App runner bootstrap fails | Missing App permissions, installation ID, or private key | Verify GitHub App setup and repo variables/secrets |

## 15. Recommended security defaults

Use these defaults unless your workload requires otherwise:

1. Use OIDC instead of client secrets.
2. Scope federated credentials to a specific branch, tag, environment, or pull request scenario.
3. Store non-secret IDs as variables and true secrets as secrets.
4. Assign RBAC at the narrowest practical scope.
5. Prefer GitHub environments with approvals for production.
6. Avoid exposing private data-plane resources to public GitHub-hosted runners.
7. Use ephemeral self-hosted runners for private deployments.
8. Avoid long-lived PATs; prefer GitHub App authentication for runner automation.
9. Add preflight checks before mutating Azure resources.
10. Mask sensitive output and avoid printing tokens, connection strings, or deployment secrets.

