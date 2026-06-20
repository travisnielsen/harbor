variable "name_prefix" {
  type        = string
  default     = "cadence"
  description = "Prefix used in resource names."
}

variable "resource_group_name" {
  type        = string
  default     = null
  description = "Optional resource group name override. If null, a generated name is used."
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Additional tags to apply to all resources."
}

variable "vnet_address_space" {
  type        = list(string)
  default     = ["10.40.0.0/16"]
  description = "Address space assigned to the private virtual network."
}

variable "private_endpoints_subnet_cidr" {
  type        = string
  default     = "10.40.0.0/24"
  description = "CIDR for the private endpoints subnet."
}

variable "container_apps_subnet_cidr" {
  type        = string
  default     = "10.40.1.0/24"
  description = "CIDR block for the Container Apps subnet."
}

variable "acr_agent_pool_subnet_cidr" {
  type        = string
  default     = "10.40.2.0/24"
  description = "CIDR block for the dedicated ACR agent pool subnet. Only used when acr_build_mode is 'private'."
}

variable "subscription_id" {
  type        = string
  description = "Azure subscription ID used for deployment."
}

variable "region" {
  type        = string
  default     = "westus3"
  description = "Azure region for private networking resources."
}

variable "github_federated_principal_object_id" {
  type        = string
  default     = null
  description = "Optional object ID of the GitHub OIDC federated service principal used by CI/CD and private runner workflows. This must be the Enterprise Application (service principal) object ID, not the App Registration object ID."
}

variable "github_runner_identity_name" {
  type        = string
  default     = "cadence-gh-runner-id"
  description = "User-assigned managed identity name used by the private GitHub runner Container Apps job."
}

variable "acr_build_mode" {
  type        = string
  default     = "public"
  description = "ACR build execution mode: public uses Azure-hosted ACR Tasks; private uses the private ACR agent pool."

  validation {
    condition     = contains(["public", "private"], var.acr_build_mode)
    error_message = "acr_build_mode must be either 'public' or 'private'."
  }
}

variable "github_runner_job_name" {
  type        = string
  default     = "demo-gh-runner-job"
  description = "Name of the Container Apps job used for the private GitHub Actions runner."
}

variable "github_app_private_key_secret_value" {
  type        = string
  sensitive   = true
  default     = ""
  description = "Private key value to store in Key Vault as secret 'github-app-private-key'. Leave empty to skip secret creation."
}

# GitHub organization or user that owns the repository where this runner registers.
variable "github_owner" {
  type        = string
  default     = ""
  description = "GitHub owner (organization or user) for the target repository."
}

# GitHub repository name where this runner will be attached.
variable "github_repo" {
  type        = string
  default     = ""
  description = "GitHub repository name for runner registration."
}

# GitHub App ID used by the runner scaler to request registration tokens.
variable "github_app_id" {
  type        = string
  default     = ""
  description = "GitHub App ID used by the private runner integration."
}

# GitHub App installation ID tied to the target org/repo.
variable "github_app_installation_id" {
  type        = string
  default     = ""
  description = "GitHub App installation ID for the target owner/repository."
}

# Runner image tag pulled from ACR for the Container Apps job execution.
variable "runner_image_tag" {
  type        = string
  default     = "latest"
  description = "Tag for the cadence-gh-runner container image in ACR."
}
