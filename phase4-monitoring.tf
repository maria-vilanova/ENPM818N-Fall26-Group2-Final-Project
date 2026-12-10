# PHASE 4: CLOUDWATCH DASHBOARD (stress testing + monitoring)
# Uses resource references, so the dashboard follows every teardown/redeploy.
# CloudFront and WAF widgets appear only when their IDs are set in terraform.tfvars.

variable "cloudfront_distribution_id" {
  description = "Phase 3 CloudFront distribution ID (empty hides the widget)"
  type        = string
  default     = ""
}

variable "waf_web_acl_name" {
  description = "Phase 2 WAF web ACL name on the ALB (empty hides the widget)"
  type        = string
  default     = ""
}

locals {
  p4_asg   = aws_autoscaling_group.autoscaling_group.name
  p4_alb   = aws_lb.alb.arn_suffix
  p4_tg    = aws_lb_target_group.alb_target_group.arn_suffix
  p4_db    = aws_db_instance.db_instance.identifier
  p4_alarm = "arn:aws:cloudwatch:${var.aws_region}:${data.aws_caller_identity.current.account_id}:alarm"

  p4_core_widgets = [
    {
      type = "alarm", x = 0, y = 0, width = 24, height = 3
      properties = {
        title = "Alarm status"
        alarms = [
          aws_cloudwatch_metric_alarm.cpu_high.arn,
          aws_cloudwatch_metric_alarm.requests_high.arn,
          aws_cloudwatch_metric_alarm.combined_scale_in_alarm.arn,
          "${local.p4_alarm}:enpm818n-latency-cloudfront",
          "${local.p4_alarm}:enpm818n-errorrates-cloudfront",
        ]
      }
    },
    {
      type = "metric", x = 0, y = 3, width = 12, height = 6
      properties = {
        title  = "EC2 CPU utilization (ASG average, %)"
        region = var.aws_region, view = "timeSeries", stat = "Average", period = 60
        metrics = [
          ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", local.p4_asg],
        ]
        yAxis = { left = { min = 0, max = 100 } }
        annotations = {
          horizontal = [
            { label = "Scale out", value = var.cpu_high_threshold },
            { label = "Scale in", value = var.cpu_low_threshold },
          ]
        }
      }
    },
    {
      type = "metric", x = 12, y = 3, width = 12, height = 6
      properties = {
        title  = "ASG instance count"
        region = var.aws_region, view = "timeSeries", stat = "Maximum", period = 60
        metrics = [
          ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", local.p4_asg],
          ["AWS/AutoScaling", "GroupDesiredCapacity", "AutoScalingGroupName", local.p4_asg],
        ]
        yAxis = { left = { min = 0, max = 4 } }
      }
    },
    {
      type = "metric", x = 0, y = 9, width = 12, height = 6
      properties = {
        title  = "ALB requests (per minute)"
        region = var.aws_region, view = "timeSeries", stat = "Sum", period = 60
        metrics = [
          ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", local.p4_alb],
          ["AWS/ApplicationELB", "RequestCountPerTarget", "LoadBalancer", local.p4_alb, "TargetGroup", local.p4_tg],
        ]
        annotations = {
          horizontal = [
            { label = "Per-target scale out", value = var.req_high_threshold },
          ]
        }
      }
    },
    {
      type = "metric", x = 12, y = 9, width = 12, height = 6
      properties = {
        title  = "ALB 5xx error rate (%) and counts"
        region = var.aws_region, view = "timeSeries", period = 60
        metrics = [
          [{ expression = "100*(FILL(m2,0)+FILL(m3,0))/m1", label = "5xx error rate (%)", id = "e1" }],
          ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", local.p4_alb, { id = "m1", stat = "Sum", visible = false }],
          ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", local.p4_alb, { id = "m2", stat = "Sum", yAxis = "right" }],
          ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", "LoadBalancer", local.p4_alb, { id = "m3", stat = "Sum", yAxis = "right" }],
        ]
        annotations = {
          horizontal = [
            { label = "1% threshold", value = 1 },
          ]
        }
      }
    },
    {
      type = "metric", x = 0, y = 15, width = 12, height = 6
      properties = {
        title  = "ALB target response time (seconds)"
        region = var.aws_region, view = "timeSeries", period = 60
        metrics = [
          ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.p4_alb, { stat = "Average" }],
          ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.p4_alb, { stat = "p90" }],
        ]
        annotations = {
          horizontal = [
            { label = "500 ms", value = 0.5 },
          ]
        }
      }
    },
    {
      type = "metric", x = 12, y = 15, width = 12, height = 6
      properties = {
        title  = "Target health"
        region = var.aws_region, view = "timeSeries", stat = "Maximum", period = 60
        metrics = [
          ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", local.p4_tg, "LoadBalancer", local.p4_alb],
          ["AWS/ApplicationELB", "UnHealthyHostCount", "TargetGroup", local.p4_tg, "LoadBalancer", local.p4_alb],
        ]
        yAxis = { left = { min = 0, max = 4 } }
      }
    },
    {
      type = "metric", x = 0, y = 21, width = 12, height = 6
      properties = {
        title  = "RDS CPU (%) and connections"
        region = var.aws_region, view = "timeSeries", stat = "Average", period = 60
        metrics = [
          ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", local.p4_db],
          ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", local.p4_db, { yAxis = "right" }],
        ]
      }
    },
    {
      type = "metric", x = 12, y = 21, width = 12, height = 6
      properties = {
        title  = "RDS IOPS and latency (seconds)"
        region = var.aws_region, view = "timeSeries", stat = "Average", period = 60
        metrics = [
          ["AWS/RDS", "ReadIOPS", "DBInstanceIdentifier", local.p4_db],
          ["AWS/RDS", "WriteIOPS", "DBInstanceIdentifier", local.p4_db],
          ["AWS/RDS", "ReadLatency", "DBInstanceIdentifier", local.p4_db, { yAxis = "right" }],
          ["AWS/RDS", "WriteLatency", "DBInstanceIdentifier", local.p4_db, { yAxis = "right" }],
        ]
      }
    },
  ]

  # CloudFront metrics are global and published in us-east-1
  p4_cloudfront_widgets = [
    for id in compact([var.cloudfront_distribution_id]) : {
      type = "metric", x = 0, y = 27, width = 12, height = 6
      properties = {
        title  = "CloudFront requests, 5xx rate and cache hit rate"
        region = "us-east-1", view = "timeSeries", period = 300
        metrics = [
          ["AWS/CloudFront", "Requests", "DistributionId", id, "Region", "Global", { stat = "Sum" }],
          ["AWS/CloudFront", "5xxErrorRate", "DistributionId", id, "Region", "Global", { stat = "Average", yAxis = "right" }],
          ["AWS/CloudFront", "CacheHitRate", "DistributionId", id, "Region", "Global", { stat = "Average", yAxis = "right" }],
        ]
      }
    }
  ]

  p4_waf_widgets = [
    for acl in compact([var.waf_web_acl_name]) : {
      type = "metric", x = 12, y = 27, width = 12, height = 6
      properties = {
        title  = "WAF allowed vs blocked requests"
        region = var.aws_region, view = "timeSeries", stat = "Sum", period = 60
        metrics = [
          ["AWS/WAFV2", "AllowedRequests", "WebACL", acl, "Region", var.aws_region, "Rule", "ALL"],
          ["AWS/WAFV2", "BlockedRequests", "WebACL", acl, "Region", var.aws_region, "Rule", "ALL"],
        ]
      }
    }
  ]
}

resource "aws_cloudwatch_dashboard" "phase4" {
  dashboard_name = "${local.name_prefix}-dashboard"

  dashboard_body = jsonencode({
    widgets = concat(local.p4_core_widgets, local.p4_cloudfront_widgets, local.p4_waf_widgets)
  })
}

output "dashboard_url" {
  description = "CloudWatch dashboard for Phase 4 monitoring"
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards/dashboard/${aws_cloudwatch_dashboard.phase4.dashboard_name}"
}