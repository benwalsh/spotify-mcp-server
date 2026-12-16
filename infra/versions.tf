# Managed with OpenTofu (tofu init/plan/apply), like snath and culfinbirds.
terraform {
  # 1.10 is the first OpenTofu release with S3-native state locking (use_lockfile).
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # 6.28 added invoked_via_function_url to aws_lambda_permission.
      version = "~> 6.28"
    }
  }

  # Partial configuration: the bucket and region come from backend.hcl (gitignored), so
  # nothing account-specific is committed. tofu init -backend-config=backend.hcl
  backend "s3" {
    key          = "spotify-mcp/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  # Refuses to plan or apply against any account but the one in terraform.tfvars.
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      project    = "spotify-mcp"
      managed_by = "opentofu"
    }
  }
}

locals {
  name = "spotify-mcp"
}
