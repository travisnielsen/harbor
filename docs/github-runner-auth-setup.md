# GitHub Runner Authentication Setup

This runbook explains how to procure and configure authentication inputs used by the private self-hosted runner bootstrap in this repository.

It supports two approaches:

1. GitHub App (recommended)
2. PAT registration-token fallback (non-GitHub App)

## Ownership Model

Many teams split responsibilities between GitHub platform ownership and Azure platform ownership.

| Area | Typical owner | Responsibilities |
| --- | --- | --- |
| GitHub App or PAT setup | GitHub platform team | Create GitHub App or PAT, install app, generate private key, provide installation/app IDs, set repo variables and secrets |
| Azure identity and infrastructure | Azure platform team | Provision Azure identity, RBAC, networking, runner job/container resources |
| Workflow and repository wiring | Shared | Confirm required variables/secrets are present, run bootstrap workflow, troubleshoot authentication mode |

## Inputs Used By This Repo

The bootstrap workflow and runner container expect one of these authentication modes.

### Mode A: GitHub App (recommended)

| Type | Name | Purpose |
| --- | --- | --- |
| Variable | `GH_RUNNER_APP_ID` | GitHub App ID |
| Variable | `GH_RUNNER_INSTALLATION_ID` | Installation ID for the org/repo installation |
| Secret | `GH_RUNNER_APP_PRIVATE_KEY` | PEM private key for the GitHub App |

### Mode B: PAT fallback (non-App)

| Type | Name | Purpose |
| --- | --- | --- |
| Secret | `GH_RUNNER_PAT` | Token used to call registration-token endpoints |

Notes:

1. If both modes are present, this repo uses GitHub App mode.
2. The registration token returned by GitHub expires after 1 hour [3][4].

## Recommended Path: GitHub App

### Step 1: Create the GitHub App (GitHub platform team)

Register a new app in GitHub settings:

1. Go to GitHub settings for the owning account or organization.
2. Open Developer settings, then GitHub Apps, then New GitHub App.
3. Give it a clear name (for example, `harbor-runner-bootstrap`).
4. Set minimal permissions for runner automation.

Source: GitHub documentation for registering a GitHub App [1].

Recommended repository permissions for this runner flow:

| Permission | Access |
| --- | --- |
| Actions | Read-only |
| Administration | Read and write |
| Metadata | Read-only |

Source: GitHub REST self-hosted runner endpoints require repository or organization admin access for registration token endpoints [3][4].

Confirmed minimal permissions for this repository:

1. `Actions: Read-only`
2. `Administration: Read and write`
3. `Metadata: Read-only` (mandatory)

Why this is sufficient here:

1. Harbor bootstrap uses repo-scoped runner registration (`runnerScope=repo`) and calls registration-token flows from that context [6].
2. GitHub documents repository admin-level authorization requirements for repository runner registration-token endpoints [3].

Webhook subscriptions are not required for this bootstrap pattern.

### Step 2: Install the App

Install the app on the target owner and repository scope used by the runner.

1. Install on organization or user owner used in `GH_RUNNER_REPO_OWNER`.
2. If installation is repository-scoped, include the target repo used in `GH_RUNNER_REPO_NAME`.

### Step 3: Generate and store private key

From the GitHub App settings page:

1. Generate a private key.
2. Download the `.pem` file.
3. Store key material in repository secret `GH_RUNNER_APP_PRIVATE_KEY`.

Important handling:

1. Store the full PEM (including BEGIN/END lines) as secret value.
2. Do not commit the PEM to source control.

### Step 4: Capture App ID and Installation ID

Set the following repository variables:

1. `GH_RUNNER_APP_ID`: from the GitHub App settings page.
2. `GH_RUNNER_INSTALLATION_ID`: from the app installation.

You can obtain the installation ID via API if needed:

```bash
curl -sS -H "Authorization: Bearer <app-or-user-token>" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/repos/<owner>/<repo>/installation | jq -r '.id'
```

### Step 5: Validate in workflow

Run the one-time bootstrap workflow and confirm it reports GitHub App mode:

1. Workflow: `.github/workflows/bootstrap-private-runner.yml`
2. Expected log line: `Using GitHub App mode (recommended).`

## Non-App Path: PAT Registration Token Fallback

Use this only if a GitHub App cannot be provisioned yet.

### Step 1: Create a PAT (GitHub platform team)

Choose a PAT type that can call self-hosted runner registration token APIs.

For classic PATs, GitHub documents these scopes:

1. Repository runner scope: `repo` [3]
2. Organization runner scope: `admin:org` and `repo` for private repos [4]

Source: GitHub REST self-hosted runner endpoints for repository and organization registration tokens [3][4].

Store the PAT in repository secret `GH_RUNNER_PAT`.

### Step 2: Verify token can mint a registration token

Repository-scoped example:

```bash
curl -sS -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $GH_RUNNER_PAT" \
  https://api.github.com/repos/<owner>/<repo>/actions/runners/registration-token
```

Organization-scoped example:

```bash
curl -sS -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $GH_RUNNER_PAT" \
  https://api.github.com/orgs/<org>/actions/runners/registration-token
```

Expected result includes:

1. `token` [3][4]
2. `expires_at` [3][4]

### Step 3: Validate in workflow

Run bootstrap workflow and confirm fallback mode:

1. Workflow: `.github/workflows/bootstrap-private-runner.yml`
2. Expected warning: `Using PAT fallback mode.`

## Repository Configuration Checklist

Set these values in GitHub repository settings:

1. Variables: `GH_RUNNER_APP_ID`, `GH_RUNNER_INSTALLATION_ID` (App mode)
2. Secret: `GH_RUNNER_APP_PRIVATE_KEY` (App mode)
3. Secret: `GH_RUNNER_PAT` (PAT fallback only)
4. Optional variables: `GH_RUNNER_REPO_OWNER`, `GH_RUNNER_REPO_NAME`

The `scripts/update-gh-vars.sh` script intentionally does not set GitHub App credentials automatically.

## How This Maps To Runtime

The runner entrypoint chooses auth mode at startup:

1. Uses GitHub App mode if `GH_APP_ID`, `GH_APP_INSTALLATION_ID`, and `GH_APP_PRIVATE_KEY` are present [7].
2. Otherwise uses `GITHUB_PAT` if provided [7].
3. Fails if neither credential set is available.

In workflow wiring, repo values are mapped as:

1. `GH_RUNNER_APP_ID` -> runtime `GH_APP_ID`
2. `GH_RUNNER_INSTALLATION_ID` -> runtime `GH_APP_INSTALLATION_ID`
3. `GH_RUNNER_APP_PRIVATE_KEY` -> runtime `GH_APP_PRIVATE_KEY`
4. `GH_RUNNER_PAT` -> runtime `GITHUB_PAT`

## References

- [1] [GitHub App registration](https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app)
- [2] [GitHub REST self-hosted runners overview](https://docs.github.com/en/rest/actions/self-hosted-runners)
- [3] [GitHub REST create registration token for repository](https://docs.github.com/en/rest/actions/self-hosted-runners#create-a-registration-token-for-a-repository)
- [4] [GitHub REST create registration token for organization](https://docs.github.com/en/rest/actions/self-hosted-runners#create-a-registration-token-for-an-organization)
- [5] [GitHub REST get repository installation](https://docs.github.com/en/rest/apps/installations#get-a-repository-installation-for-the-authenticated-app)
- [6] [Harbor bootstrap workflow](.github/workflows/bootstrap-private-runner.yml)
- [7] [Harbor runner entrypoint](infra/github-runner/entrypoint.sh)