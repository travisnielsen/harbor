## Summary
Describe the change and why it is needed.

## Scope
- [ ] Workflows (.github/workflows)
- [ ] Terraform (infra/terraform)
- [ ] Runner image/bootstrap (infra/github-runner)
- [ ] Scripts (scripts)
- [ ] Documentation (README/docs)

## Validation
List what you ran locally or in CI.

```bash
terraform -chdir=infra/terraform fmt -check -recursive
terraform -chdir=infra/terraform init -backend=false
terraform -chdir=infra/terraform validate
bash -n scripts/update-gh-vars.sh
bash -n infra/github-runner/entrypoint.sh
```

## Azure/GitHub Integration Checklist
- [ ] Workflow changes keep OIDC login pattern (`permissions: id-token: write` + `azure/login`).
- [ ] New variables are non-secret repository variables unless sensitive.
- [ ] Sensitive data remains in GitHub Secrets only.
- [ ] Terraform provider/version conventions remain aligned with existing files.

## Testing Notes
Include links to workflow runs, plan output, or log excerpts.
