variable "account_id" {
  description = "The AWS account this stack lives in. Applies to any other account are refused."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-west-1"
}

variable "github_repository" {
  description = <<-EOT
    The fork that deploys, in GitHub's immutable OIDC subject form (owner@id/repo@id), so a
    renamed or re-created repository of the same name cannot assume the deploy role. Check with
    gh api repos/OWNER/REPO/actions/oidc/customization/sub; with the default subject template use
    plain owner/repo.
  EOT
  type        = string
}

variable "image_tag" {
  description = "Seeds the function's image on the first apply. Later deploys come from the workflow, and apply keeps them."
  type        = string
}

variable "resource_url" {
  description = <<-EOT
    The exact URL claude.ai connects to: the function URL followed by mcp, such as
    https://abc123.lambda-url.eu-west-1.on.aws/mcp. Unknown until the first apply makes the
    function URL, so leave it empty then, and set it from the mcp_url output and apply again.
  EOT
  type        = string
  default     = ""
}
