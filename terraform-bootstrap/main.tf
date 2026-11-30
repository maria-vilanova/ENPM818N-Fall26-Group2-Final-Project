terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project = "enpm818n-finalproject"
    }
  }
}

resource "aws_s3_bucket" "terraform_state" {
  bucket = "enpm818n-group2-shared-terraform-state" # Must be globally unique

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket                  = aws_s3_bucket.terraform_state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "shared_state_bucket_arn" {
  description = "ARN of S3 bucket storing shared Terraform state for ENPM818N final project"
  value       = aws_s3_bucket.terraform_state.arn
}

output "shared_state_bucket_id" {
  description = "ID of S3 bucket storing shared Terraform state for ENPM818N final project"
  value       = aws_s3_bucket.terraform_state.id
}

output "shared_state_bucket_domain" {
  description = "Domain name of S3 bucket storing shared Terraform state for ENPM818N final project"
  value       = aws_s3_bucket.terraform_state.bucket_domain_name
}