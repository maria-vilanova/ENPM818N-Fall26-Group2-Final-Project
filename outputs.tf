# VPC information
output "vpc_id" {
  description = "ID of the custom VPC"
  value       = aws_vpc.vpc.id
}

# Public subnet information
output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public_subnet[*].id
}

# Private subnet information for RDS integration
output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = aws_subnet.private_subnet[*].id
}

# Availability Zones
output "availability_zones" {
  description = "Availability Zones used by the infrastructure"
  value       = aws_subnet.public_subnet[*].availability_zone
}

# Security group information
output "alb_security_group_id" {
  description = "Security group ID for the ALB"
  value       = aws_security_group.alb_sg.id
}

output "app_security_group_id" {
  description = "Security group ID for application EC2 instances"
  value       = aws_security_group.app_sg.id
}

output "database_security_group_id" {
  description = "Security group ID for RDS integration"
  value       = aws_security_group.database_sg.id
}

# Custom AMI information
output "custom_ami_id" {
  description = "ID of the custom Ubuntu application AMI"
  value       = aws_ami_from_instance.custom_ami.id
}

# EC2 launch template information
output "launch_template_id" {
  description = "ID of the EC2 launch template"
  value       = aws_launch_template.launch_template.id
}

# Application Load Balancer information
output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = aws_lb.alb.arn
}

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = aws_lb.alb.dns_name
}

output "application_url" {
  description = "HTTP URL of the e-commerce application"
  value       = "http://${aws_lb.alb.dns_name}"
}

output "health_check_url" {
  description = "URL for verifying Apache and PHP availability"
  value       = "http://${aws_lb.alb.dns_name}/health.php"
}

# Target group information
output "target_group_arn" {
  description = "ARN of the ALB target group"
  value       = aws_lb_target_group.alb_target_group.arn
}

# Auto Scaling Group information
output "asg_name" {
  description = "Name of the Auto Scaling Group"
  value       = aws_autoscaling_group.autoscaling_group.name
}

output "asg_arn" {
  description = "ARN of the Auto Scaling Group"
  value       = aws_autoscaling_group.autoscaling_group.arn
}

# Auto Scaling CloudWatch Alarm information
output "cpu_high_alarm_arn" {
  description = "ARN of the high CPU utilization CloudWatch alarm for scale-out"
  value       = aws_cloudwatch_metric_alarm.cpu_high.arn
}

output "requests_high_alarm_arn" {
  description = "ARN of the high ALB request-count CloudWatch alarm for scale-out"
  value       = aws_cloudwatch_metric_alarm.requests_high.arn
}

output "combined_low_alarm_arn" {
  description = "ARN of the combined low CPU and low request-count CloudWatch alarm for scale-in"
  value       = aws_cloudwatch_metric_alarm.combined_scale_in_alarm.arn
}

# EC2 IAM role information
output "ec2_iam_role_name" {
  description = "Name of the IAM role used by EC2 instances"
  value       = aws_iam_role.ec2_role.name
}

output "ec2_instance_profile_name" {
  description = "Name of the EC2 instance profile"
  value       = aws_iam_instance_profile.ec2_profile.name
}

# RDS Database information
output "database_endpoint" {
  description = "Endpoint of RDS MySQL database instance"
  value       = aws_db_instance.db_instance.endpoint
}

# KMS / Secrets Manager information
output "secret_arn" {
  description = "ARN of KMS secret used by RDS instance"
  value       = aws_db_instance.db_instance.master_user_secret[0].secret_arn
}