# Copilot Instructions

Use the repository guidance in [AGENTS.md](../AGENTS.md) as the source of truth.

Prefer minimal, targeted changes that keep workflows, infrastructure, and helper scripts aligned with the existing repository conventions.

## Language And Surface Conventions

- GitHub Actions: preserve OIDC auth (`permissions: id-token: write` with `azure/login`) and keep shell steps strict with `set -euo pipefail`.
- Terraform: keep provider versions and variable naming consistent with `infra/terraform/providers.tf` and `infra/terraform/variables.tf`.
- Shell scripts: keep scripts POSIX/Bash friendly and validate with `bash -n` for parse safety.
- PowerShell scripts: retain existing argument and naming conventions in `scripts/setup-ghithub-actions.ps1`.

## Test And Validation Conventions

Run these commands for changes that touch workflow, Terraform, or shell surfaces:

```bash
terraform -chdir=infra/terraform fmt -check -recursive
terraform -chdir=infra/terraform init -backend=false
terraform -chdir=infra/terraform validate
bash -n scripts/update-gh-vars.sh
bash -n infra/github-runner/entrypoint.sh
```

## Maintenance Matrix

| If you change | Also review | Why |
|---|---|---|
| `infra/terraform/*.tf` | `infra/terraform/terraform.tfvars.example`, `scripts/update-gh-vars.sh`, `docs/github-actions-design.md` | Terraform output/variable drift impacts automation setup and docs. |
| `.github/workflows/bootstrap-private-runner.yml` | `infra/github-runner/Dockerfile`, `infra/github-runner/entrypoint.sh`, `infra/terraform/devops.tf` | Runner bootstrap behavior spans workflow, image, and infrastructure wiring. |
| `.github/workflows/api.yml` | repo variables documented in scripts and Terraform outputs, plus backend Docker build context | Deploy workflow assumes specific variable names and image paths. |
| `infra/github-runner/Dockerfile` or `infra/github-runner/entrypoint.sh` | `.github/workflows/bootstrap-private-runner.yml` | Runtime changes must match the image and startup behavior used by the bootstrap job. |
| `scripts/update-gh-vars.sh` | `infra/terraform` outputs and workflow env variable references | Script maps Terraform outputs to GitHub variables consumed by workflows. |