# Retrieve an official Canonical Ubuntu 24.04 LTS AMI
data "aws_ami" "base_ami" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# Temporary EC2 instance used to prepare the custom AMI
resource "aws_instance" "ami_builder" {
  ami                         = data.aws_ami.base_ami.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public_subnet[0].id
  associate_public_ip_address = true

  # Make sure builder is replaced every time the startup script changes
  user_data_replace_on_change = true

  vpc_security_group_ids = [
    aws_security_group.app_sg.id
  ]

  iam_instance_profile = aws_iam_instance_profile.ec2_profile.name

  # Execute application installation during initial boot
  # Pass in information needed for RDS and KMS setup
  # user_data                   = file("${path.module}/scripts/ami-setup.sh")
  # user_data_replace_on_change = true
  user_data = templatefile("${path.module}/scripts/ami-setup.sh", {
    region     = var.aws_region
    db_host    = aws_db_instance.db_instance.address
    db_port    = aws_db_instance.db_instance.port
    db_name    = aws_db_instance.db_instance.db_name
    secret_arn = aws_db_instance.db_instance.master_user_secret[0].secret_arn
  })

  # Require Instance Metadata Service Version 2
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Encrypted root storage
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 16
    encrypted             = true
    delete_on_termination = true

    tags = {
      Name = "${local.name_prefix}-ami-builder-root"
    }
  }

  tags = {
    Name = "${local.name_prefix}-ami-builder"
  }

  # Prevent replacement when stopping the AMI builder
  # releases its automatically assigned public IPv4 address
  lifecycle {
    ignore_changes = [associate_public_ip_address]
  }

  # Ensure network connectivity and SSM permissions are ready
  # Ensure RDS database and KMS permissions are ready
  depends_on = [
    aws_route_table_association.public_association,
    aws_vpc_security_group_egress_rule.app_outbound,
    aws_vpc_security_group_ingress_rule.database_mysql,
    aws_iam_role_policy_attachment.ssm_policy,
    aws_db_instance.db_instance,
    aws_iam_role_policy_attachment.secrets_manager_policy
  ]
}