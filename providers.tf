provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project = "enpm818n-finalproject"
    }
  }
}