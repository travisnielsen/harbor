# Repository Instructions

This repository contains workflows, infrastructure, and helper scripts. The main surfaces are:

- `.github/workflows/` for workflow logic and bootstrap automation
- `infra/terraform/` for Azure infrastructure and identity wiring
- `infra/github-runner/` for the private runner image and entrypoint
- `docs/github-actions-design.md` for the intended deployment and identity model
- `scripts/` for repo utilities and environment setup helpers

When making changes:

- Preserve the existing naming scheme for variables and resources that already exist in the repo.
- Keep GitHub Actions jobs aligned with the current OIDC pattern: `permissions: id-token: write` plus `azure/login`.
- Treat secrets carefully. Prefer repository variables for non-secret Azure/GitHub identifiers and secrets only for private keys, PATs, or other sensitive values.
- For shell steps, keep `set -euo pipefail` unless there is a specific reason not to.
- For Terraform, stay consistent with the pinned provider versions and the existing variable names and defaults.
- Make the smallest change that fits the request, and avoid unrelated refactors.

Validation expectations:

- For workflow edits, check the YAML and shell logic carefully.
- For Terraform edits, run formatting and a targeted validation step when available.
- For runner bootstrap changes, verify the workflow still matches the repo’s documented runner model.
