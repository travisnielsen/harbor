# Harbor

Accelerating GitHub DevOps automation for enterprise environments with private networking.

Harbor is an infrastructure accelerator for designing and deploying GitHub automation in Azure-based enterprise environments. It focuses on the pieces that make private-networked DevOps practical: bootstrap workflows, self-hosted runner infrastructure, containerized execution, and the surrounding Terraform and operational glue.

Use Harbor when you need a starting point for secure, repeatable GitHub Actions infrastructure in environments that cannot rely on fully public access paths.

## Contributing

1. Create a feature branch from `main`.
2. Make focused changes in the relevant surface (`.github/workflows`, `infra/terraform`, `infra/github-runner`, or `scripts`).
3. Run validation before opening a PR:

	```bash
	terraform -chdir=infra/terraform fmt -check -recursive
	terraform -chdir=infra/terraform init -backend=false
	terraform -chdir=infra/terraform validate
	bash -n scripts/update-gh-vars.sh
	bash -n infra/github-runner/entrypoint.sh
	```

4. Open a pull request using `.github/PULL_REQUEST_TEMPLATE.md` and include relevant output from your validation steps.
