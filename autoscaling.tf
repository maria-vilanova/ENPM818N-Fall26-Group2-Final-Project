# Auto Scaling Group for the e-commerce application
resource "aws_autoscaling_group" "autoscaling_group" {
  name = "${local.name_prefix}-asg"

  min_size         = var.asg_min_size
  desired_capacity = var.asg_desired_capacity
  max_size         = var.asg_max_size

  # Launch instances across both public subnets
  vpc_zone_identifier = aws_subnet.public_subnet[*].id

  # Register instances with the ALB target group
  target_group_arns = [
    aws_lb_target_group.alb_target_group.arn
  ]

  # Use load balancer health checks
  health_check_type         = "ELB"
  health_check_grace_period = 300

  # Use the custom AMI-based launch template
  launch_template {
    id      = aws_launch_template.launch_template.id
    version = aws_launch_template.launch_template.latest_version
  }

  tag {
    key                 = "Name"
    value               = "${local.name_prefix}-webserver"
    propagate_at_launch = true
  }

  tag {
    key                 = "Project"
    value               = "enpm818n-finalproject"
    propagate_at_launch = true
  }

  # Allow scaling policies to manage desired capacity
  lifecycle {
    ignore_changes = [desired_capacity]
  }

  # Track enabled metrics defined in Console
  enabled_metrics = [
    "GroupAndWarmPoolDesiredCapacity",
    "GroupAndWarmPoolTotalCapacity",
    "GroupDesiredCapacity",
    "GroupInServiceCapacity",
    "GroupInServiceInstances",
    "GroupMaxSize",
    "GroupMinSize",
    "GroupPendingCapacity",
    "GroupPendingInstances",
    "GroupStandbyCapacity",
    "GroupStandbyInstances",
    "GroupTerminatingCapacity",
    "GroupTerminatingInstances",
    "GroupTerminatingRetainedCapacity",
    "GroupTerminatingRetainedInstances",
    "GroupTotalCapacity",
    "GroupTotalInstances",
    "WarmPoolDesiredCapacity",
    "WarmPoolMinSize",
    "WarmPoolPendingCapacity",
    "WarmPoolPendingRetainedCapacity",
    "WarmPoolTerminatingCapacity",
    "WarmPoolTerminatingRetainedCapacity",
    "WarmPoolTotalCapacity",
    "WarmPoolWarmedCapacity",
  ]

  # Ensure the ALB listener and networking are ready
  depends_on = [
    aws_lb_listener.alb_listener,
    aws_route_table_association.public_association,
    aws_vpc_security_group_ingress_rule.app_http,
    aws_vpc_security_group_egress_rule.alb_to_app,
    aws_vpc_security_group_egress_rule.app_outbound
  ]
}

# CPU utilization scale-out policy (required parameter)
# Using StepScaling to allow custom CloudWatch alarm configuration
resource "aws_autoscaling_policy" "cpu_scaling" {
  name                      = "${local.name_prefix}-cpu-scaling"
  policy_type               = "StepScaling"
  adjustment_type           = "ChangeInCapacity"
  estimated_instance_warmup = 180
  autoscaling_group_name    = aws_autoscaling_group.autoscaling_group.name

  # If CPU within certain % over base 'high' threshold, add 1 instance
  # e.g. if CPU high threshold is 70% and scaling bound is 15% : region would be 70% <= CPU < 85%
  step_adjustment {
    scaling_adjustment          = 1
    metric_interval_lower_bound = 0
    metric_interval_upper_bound = var.cpu_step_scaling_bounds
  }

  # If CPU is more that certain % over base 'high' threshold, add 2 instances
  # e.g. if CPU high threshold is 70% and scaling bound is 15% : region would be 85% < CPU
  step_adjustment {
    scaling_adjustment          = 2
    metric_interval_lower_bound = var.cpu_step_scaling_bounds
  }

  # Base threshold set by matching CloudWatch metric alarm
}

# ALB request count scale-out policy (chosen second parameter)
# Using StepScaling to allow custom CloudWatch alarm configuration
resource "aws_autoscaling_policy" "request_scaling" {
  name                      = "${local.name_prefix}-alb-req-scaling"
  policy_type               = "StepScaling"
  adjustment_type           = "ChangeInCapacity"
  estimated_instance_warmup = 180
  autoscaling_group_name    = aws_autoscaling_group.autoscaling_group.name

  # If Request Count within certain amount over base 'high' threshold, add 1 instance
  # e.g. if high threshold is 200 requests and scaling bound is 100 : region would be 200 <= request-count < 300
  step_adjustment {
    scaling_adjustment          = 1
    metric_interval_lower_bound = 0
    metric_interval_upper_bound = var.req_step_scaling_bounds
  }

  # If Request Count is more that certain amount over base 'high' threshold, add 2 instances
  # e.g. if high threshold is 200 requests and scaling bound is 100 : region would be 300 < request-count
  step_adjustment {
    scaling_adjustment          = 2
    metric_interval_lower_bound = var.req_step_scaling_bounds
  }

  # Base threshold set by matching CloudWatch metric alarm
}

# Combined scale-in policy: remove 1 instance if both CPU and requests metrics are low
# Will be triggered by a CloudWatch combined metric alarm
resource "aws_autoscaling_policy" "combined_scale_in" {
  name                   = "${local.name_prefix}-combined-scale-in"
  policy_type            = "SimpleScaling"
  scaling_adjustment     = -1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 300
  autoscaling_group_name = aws_autoscaling_group.autoscaling_group.name
}