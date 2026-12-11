terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.40, < 7.0"
    }
  }
}

provider "aws" {
  region = var.region

  # Every resource gets these tags automatically. The student IAM policy REQUIRES them,
  # and the instructor's cleanup script finds your stuff by them.
  default_tags {
    tags = local.tags
  }
}
