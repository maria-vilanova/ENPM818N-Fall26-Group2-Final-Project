# File to define RDS MySQL database and encryption

# ==========================================
# RDS DATABASE SETUP
# ==========================================

# DB subnet group (use only private subnets)
resource "aws_db_subnet_group" "db_subnet_group" {
  name       = "${local.name_prefix}-db-subnets"
  subnet_ids = aws_subnet.private_subnet[*].id

  tags = {
    Name = "${local.name_prefix}-db-subnets"
  }
}

# Define DB instance with RDS MySQL, multi-AZ and KMS encryption
resource "aws_db_instance" "db_instance" {
  identifier        = "${local.name_prefix}-ecommerce-mysql-db"
  engine            = "mysql"
  engine_version    = "8.0"
  instance_class    = var.db_instance_type
  allocated_storage = 20
  storage_type      = "gp3"

  db_name  = var.db_name
  username = var.db_username

  # Multi-AZ deployment and KMS encryption
  multi_az                      = true
  storage_encrypted             = true
  kms_key_id                    = aws_kms_key.rds_kms_key.arn
  master_user_secret_kms_key_id = aws_kms_key.rds_kms_key.arn
  manage_master_user_password   = true

  db_subnet_group_name   = aws_db_subnet_group.db_subnet_group.name
  vpc_security_group_ids = [aws_security_group.database_sg.id]
  publicly_accessible    = false
  skip_final_snapshot    = true

  # Deletion policy
  deletion_protection = true

  tags = {
    Name = "${local.name_prefix}-ecommerce-mysql-db"
  }
}

# ==========================================
# DATA ENCRYPTION SETUP
# ==========================================

# Get current AWS caller identity to resolve account ID
data "aws_caller_identity" "current" {}

# Get current IAM session context to resolve underlying IAM role/user
data "aws_iam_session_context" "current" {
  arn = data.aws_caller_identity.current.arn
}

# Customer-Managed Symmetrical KMS Key for RDS MySQL DB
resource "aws_kms_key" "rds_kms_key" {
  description             = "KMS Key for RDS MySQL Multi-AZ & Secrets Manager"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EnableIAMUserPermissions"
        Effect = "Allow"
        Principal = {
          AWS = [
            "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root",
            data.aws_iam_session_context.current.issuer_arn
          ]
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "AllowEC2RoleDecrypt"
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.ec2_role.arn
        }
        Action   = ["kms:Decrypt"]
        Resource = "*"
      }
    ]
  })

  tags = {
    Name = "${local.name_prefix}-rds-kms-key"
  }
}

# KMS Key Alias for potential use by other resources (e.g. CloudFormation)
# Note: specific AWS-required syntax for KMS alias (alias/...)
resource "aws_kms_alias" "rds_kms_alias" {
  name          = "alias/${local.name_prefix}-ecommerce-app-key"
  target_key_id = aws_kms_key.rds_kms_key.key_id
}