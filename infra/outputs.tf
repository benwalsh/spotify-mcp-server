output "mcp_url" {
  description = "The URL to give claude.ai as the custom connector, and to set as resource_url."
  value       = "${aws_lambda_function_url.app.function_url}mcp"
}

output "resource_url_matches" {
  description = "False until resource_url is set to mcp_url and applied."
  value       = var.resource_url == "${aws_lambda_function_url.app.function_url}mcp"
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "github_deploy_role_arn" {
  description = "Set as the AWS_ROLE_ARN variable of the GitHub repository."
  value       = aws_iam_role.github_deploy.arn
}
