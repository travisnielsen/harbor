# Azure Entra ID and Federated Identity Setup

This runbook explains how to create Azure identities and configure federated credentials for GitHub Actions deployments. This is the responsibility of the Entra ID or identity team.

## 1. Decide the identity model

Choose one of these approaches for GitHub Actions to authenticate to Azure:

| Model | Description | When to use |
| --- | --- | --- |
| **Federated Service Principal** | Service principal with OpenID Connect (OIDC) federated credentials [1] | Recommended: no secrets in GitHub; credentials are short-lived OIDC tokens [2] |
| **Non-federated Service Principal** | Service principal with client secret stored as GitHub secret [3] | Legacy or when OIDC is not available; requires secret rotation |

Both models use service principals; the difference is credential type: federated (OIDC tokens) vs. secret-based.

If you have specific requirements, consult your organization's identity policies.

## 2. Create the Azure identity

You determine which model the organization uses, then work with the identity team to create the service principal and (for federated model) the federated credential.

### 2a. For Federated OIDC model: Provide subject to Identity team

You provide these values to the identity team to create the federated credential:

| Value | Description | Example |
| --- | --- | --- |
| GitHub owner | Organization or user name | `my-org` |
| GitHub repo | Repository name | `my-repo` |
| Branch name | Branch for deployments | `main` |
| Audience | Fixed for GitHub Actions | `api://AzureADTokenExchange` |

The subject for the federated credential will be:

```text
repo:<github-owner>/<github-repo>:ref:refs/heads/<branch-name>
```

The identity team then:

1. Creates an app registration and service principal
2. Configures the federated credential with the subject and audience above
3. Returns to you:
   - Client ID
   - Service principal object ID
   - Tenant ID (if not already known)

### 2b. For Non-federated Service Principal model: Receive from Identity team

You request the identity team create a service principal with a client secret.

The identity team:

1. Creates an app registration: `az ad app create --display-name "github-actions-<workload-name>-<environment-name>"`
2. Creates a service principal: `az ad sp create --id "$APP_ID"`
3. Generates a client secret: `az ad app credential create --id "$APP_ID" --display-name "github-actions"`
4. Returns to you:
   - Client ID
   - Service principal object ID
   - Client secret (store securely; only you and the GitHub team see this)
   - Tenant ID (if not already known)

## 3. Create federated credentials (OIDC model only)

**Skip this step if using the non-federated secret model.**

The identity team creates the federated credential using the subject that you provide in Step 2a:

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

### Common subject alternatives [2]:

| Scenario | Subject |
| --- | --- |
| Branch deployment | `repo:<github-owner>/<github-repo>:ref:refs/heads/<branch-name>` |
| Tag deployment | `repo:<github-owner>/<github-repo>:ref:refs/tags/<tag-name>` |
| Pull request workflow | `repo:<github-owner>/<github-repo>:pull_request` |
| GitHub environment | `repo:<github-owner>/<github-repo>:environment:<environment-name>` |

Use the narrowest subject that matches your deployment model.

## 4. Handoff: Distribute credentials to teams

After identity setup is complete, you distribute credentials to the appropriate teams:

### For Federated OIDC model:

You distribute these **non-secret** values:

| Team | Value | Use |
| --- | --- | --- |
| Infrastructure team | Client ID | Set as `AZURE_CLIENT_ID` in workflows |
| Infrastructure team | Service principal object ID | Used for RBAC scoping |
| Infrastructure team | Tenant ID | Set as `AZURE_TENANT_ID` in workflows |
| GitHub team | Client ID | Set as `AZURE_CLIENT_ID` in workflows |
| GitHub team | Tenant ID | Set as `AZURE_TENANT_ID` in workflows |

No secrets are exchanged; the federated credential in Azure already trusts the GitHub Actions service for this repo/branch.

### For Non-federated Secret model:

You distribute:

| Team | Value | Sensitivity | Use |
| --- | --- | --- | --- |
| Infrastructure team | Client ID | Non-secret | Set as variable |
| Infrastructure team | Service principal object ID | Non-secret | Used for RBAC scoping |
| Infrastructure team | Tenant ID | Non-secret | Set as variable |
| GitHub team | Client ID | Non-secret | Set as variable |
| GitHub team | Client secret | **SECRET** | Store as GitHub Action secret; configure in workflows |
| GitHub team | Subscription ID | Non-secret | Set as variable |
| GitHub team | Tenant ID | Non-secret | Set as variable |

The GitHub team will bundle the secret model values into a JSON secret for the `azure/login` action.

## References

- [1] [Workload identity federation (OIDC) overview](https://learn.microsoft.com/en-us/azure/active-directory/workload-identities/workload-identity-federation)
- [2] [Configure a GitHub Actions workflow with workload identity federation](https://learn.microsoft.com/en-us/azure/active-directory/workload-identities/workload-identity-federation-create-trust-github)
- [3] [Configure GitHub Actions with Azure service principal](https://learn.microsoft.com/en-us/azure/login/)
