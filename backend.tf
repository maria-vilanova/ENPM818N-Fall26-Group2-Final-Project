# Deployment coordination: use a helper backend S3 bucket to store shared deployed Terraform state
# Backend configuration in 'backend-prod.hcl' file

terraform {
  backend "s3" {}
}
