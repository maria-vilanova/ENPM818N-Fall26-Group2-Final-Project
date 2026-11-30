# File to define CloudWatch scaling alarms and other monitoring

# ==========================================
# CLOUDWATCH ALARM SETUP
# ==========================================

# CloudWatch Metric Alarm to monitor and trigger scale-out from high CPU utilization (required parameter)
# Base high CPU threshold (default): 70%
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${local.name_prefix}-cpu-high-alarm"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = var.cpu_high_threshold # defaults to 70% but can be configured

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.autoscaling_group.name
  }

  # Alarm action: triggers CPU scale-out event
  alarm_actions = [aws_autoscaling_policy.cpu_scaling.arn]

  tags = {
    Name = "${local.name_prefix}-cpu-high-alarm"
  }
}

# CloudWatch Metric Alarm to monitor and trigger scale-out from high ALB request count (chosen second parameter)
# Base ALB request count threshold (default): 200
resource "aws_cloudwatch_metric_alarm" "requests_high" {
  alarm_name          = "${local.name_prefix}-custom-requests-high-alarm"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 2
  metric_name         = "RequestCountPerTarget"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = var.req_high_threshold # defaults to 200 but can be configured

  dimensions = {
    LoadBalancer = aws_lb.alb.arn_suffix
    TargetGroup  = aws_lb_target_group.alb_target_group.arn_suffix
  }

  # Alarm action: triggers ALB requests scale-out event
  alarm_actions = [aws_autoscaling_policy.request_scaling.arn]

  tags = {
    Name = "${local.name_prefix}-custom-requests-high-alarm"
  }
}

# CloudWatch Metric Alarm to trigger scale-in only when both parameters are considered low
# i.e. Will only scale-in instances if both CPU and ALB requests are low
# Base low CPU threshold (default): 25%
# Base low ALB request count threshold (default): 50
resource "aws_cloudwatch_metric_alarm" "combined_scale_in_alarm" {
  alarm_name          = "${local.name_prefix}-cpu-custom-combined-low-alarm"
  alarm_description   = "Triggers scale-in only when BOTH CPU and ALB requests are low"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3 # longer evaluation to prevent early scale-in
  threshold           = 0

  alarm_actions = [aws_autoscaling_policy.combined_scale_in.arn]

  # Metric 1: CPU Utilization
  metric_query {
    id          = "cpu"
    return_data = false

    metric {
      metric_name = "CPUUtilization"
      namespace   = "AWS/EC2"
      period      = 60
      stat        = "Average"
      dimensions = {
        AutoScalingGroupName = aws_autoscaling_group.autoscaling_group.name
      }
    }
  }

  # Metric 2: ALB Request Count
  metric_query {
    id          = "req"
    return_data = false

    metric {
      metric_name = "RequestCountPerTarget"
      namespace   = "AWS/ApplicationELB"
      period      = 60
      stat        = "Sum"
      dimensions = {
        LoadBalancer = aws_lb.alb.arn_suffix
        TargetGroup  = aws_lb_target_group.alb_target_group.arn_suffix
      }
    }
  }

  # Combined alarm expression: Evaluates to 1 (triggers alarm) only if CPU AND Request count metrics are both 'low'
  # Metrics default to CPU < 25% and Requests < 50 but can be configured
  metric_query {
    id          = "e1"
    expression  = "IF(cpu < ${var.cpu_low_threshold} && req < ${var.req_low_threshold}, 1, 0)"
    label       = "LowCPUAndLowRequests"
    return_data = true
  }

  tags = {
    Name = "${local.name_prefix}-cpu-custom-combined-low-alarm"
  }
}