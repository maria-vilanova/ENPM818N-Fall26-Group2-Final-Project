variable "aws_region" {
  description = "AWS region for infrastructure deployment"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the custom VPC"
  type        = string
  default     = "10.0.0.0/16"
}

# NOTE: This would be a base AMI ID we've already tested in production previously
variable "base_ami_id" {
  description = "Approved base Ubuntu 24.04 LTS AMI for the EC2 AMI builder instance"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the web application"
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  description = "Minimum number of EC2 instances"
  type        = number
  default     = 1
}

variable "asg_desired_capacity" {
  description = "Desired number of EC2 instances"
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Maximum number of EC2 instances"
  type        = number
  default     = 3
}

variable "db_instance_type" {
  description = "RDS database instance type for deployment"
  type        = string
  default     = "db.t3.micro"
}

variable "db_name" {
  description = "Name of deployed RDS database instance"
  type        = string
  default     = "ecommerce_1"
}

variable "db_username" {
  description = "Username for database administrator"
  type        = string
  default     = "app-admin"
}

variable "cpu_high_threshold" {
  description = "Average CPU utilization threshold to consider high"
  type        = number
  default     = 70
}

variable "cpu_low_threshold" {
  description = "Average CPU utilization threshold to consider low"
  type        = number
  default     = 25
}

variable "req_high_threshold" {
  description = "ALB request count threshold to consider high"
  type        = number
  default     = 200
}

variable "req_low_threshold" {
  description = "ALB request count threshold to consider low"
  type        = number
  default     = 50
}

# Use this for CPU step-scaling policy
# If CPU between high-threshold and high-threshold + bounds, scale by 1 instance
# If CPU higher than high-threshold + bounds, scale by 2 instances
# Example: 70% <= CPU < (70+15)% will scale by 1; (70+15)% < CPU will scale by 2
variable "cpu_step_scaling_bounds" {
  description = "Region above CPU high threshold that marks scaling by 1 or 2 instances"
  type        = number
  default     = 15
}

# Use this for request count step-scaling policy
# If request-count between high-threshold and high-threshold + bounds, scale by 1 instance
# If request-count higher than high-threshold + bounds, scale by 2 instances
# Example: 200 <= request-count < (200+100) will scale by 1; (200+100) < request-count will scale by 2
variable "req_step_scaling_bounds" {
  description = "Region above request-count high threshold that marks scaling by 1 or 2 instances"
  type        = number
  default     = 100
}