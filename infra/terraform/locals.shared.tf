locals {
  acr_is_private = var.acr_build_mode == "private"

  github_federated_principal_object_id = var.github_federated_principal_object_id == null ? "" : trimspace(var.github_federated_principal_object_id)

  # RBAC requires a service principal object ID. Prefer resolving from client ID when provided.
  # github_federated_rbac_principal_object_id = local.github_federated_principal_client_id != "" ? data.azuread_service_principal.github_federated[0].object_id : local.github_federated_principal_object_id

  deployer_public_ip_cidr = "${trimspace(data.http.deployer_public_ip.response_body)}/32"
}

data "http" "deployer_public_ip" {
  url = "https://api.ipify.org"
}

