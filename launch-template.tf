# EC2 launch template for the Auto Scaling Group
resource "aws_launch_template" "launch_template" {
  name          = "${local.name_prefix}-launch-template"
  description   = "Launch template for ENPM818N e-commerce web servers"
  image_id      = aws_ami_from_instance.custom_ami.id
  instance_type = var.instance_type

  update_default_version = true

  # Use the EC2 Systems Manager instance profile
  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_profile.name
  }

  # Configure network connectivity
  network_interfaces {
    associate_public_ip_address = true
    delete_on_termination       = true

    security_groups = [
      aws_security_group.app_sg.id
    ]
  }

  # Require IMDSv2
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Enable one-minute EC2 CloudWatch metrics for accurate autoscaling
  monitoring {
    enabled = true
  }

  # Tag automatically launched EC2 instances
  tag_specifications {
    resource_type = "instance"

    tags = {
      Name    = "${local.name_prefix}-webserver"
      Project = "enpm818n-finalproject"
    }
  }

  # Tag automatically created EBS volumes
  tag_specifications {
    resource_type = "volume"

    tags = {
      Name    = "${local.name_prefix}-webserver-root"
      Project = "enpm818n-finalproject"
    }
  }

  tags = {
    Name = "${local.name_prefix}-launch-template"
  }

  depends_on = [
    aws_iam_role_policy_attachment.ssm_policy
  ]
}