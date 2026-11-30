terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  # Every resource gets these tags, so we can find it and filter costs by project.
  default_tags {
    tags = {
      project    = "payments-data-platform"
      managed_by = "terraform"
    }
  }
}

data "aws_caller_identity" "current" {}
