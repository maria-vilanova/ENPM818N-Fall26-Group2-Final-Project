# Wait for successful completion of the AMI builder's script before creating custom AMI
resource "time_sleep" "wait_for_ami_setup" {
  depends_on = [aws_instance.ami_builder]

  triggers = {
    instance_id = aws_instance.ami_builder.id
  }

  create_duration = "240s"
}

# Create a custom AMI from the verified Ubuntu builder
resource "aws_ami_from_instance" "custom_ami" {
  name               = "${local.name_prefix}-webserver-ami"
  description        = "Ubuntu 24.04 with Apache, PHP, e-commerce application and stress-ng"
  source_instance_id = aws_instance.ami_builder.id

  snapshot_without_reboot = true

  # Make sure Terraform waits for the builder's script to finish
  depends_on = [time_sleep.wait_for_ami_setup]

  tags = {
    Name = "${local.name_prefix}-webserver-ami"
  }
}