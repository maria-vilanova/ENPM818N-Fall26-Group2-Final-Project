variable "phase3_alert_email" {
  description = "Email address that receives Phase 3 server-error alerts."
  type        = string
}

resource "aws_sns_topic" "phase3_alerts" {
  name = "enpm818n-phase3-alerts"
}

resource "aws_sns_topic_subscription" "phase3_alert_email" {
  topic_arn = aws_sns_topic.phase3_alerts.arn
  protocol  = "email"
  endpoint  = var.phase3_alert_email
}

resource "aws_cloudfront_monitoring_subscription" "phase3" {
  distribution_id = aws_cloudfront_distribution.phase3.id

  monitoring_subscription {
    realtime_metrics_subscription_config {
      realtime_metrics_subscription_status = "Enabled"
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "phase3_latency" {
  alarm_name          = "enpm818n-latency-cloudfront"
  alarm_description   = "Median CloudFront origin response latency exceeds 500 ms."
  namespace           = "AWS/CloudFront"
  metric_name         = "OriginLatency"
  extended_statistic  = "p50"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 500
  treat_missing_data  = "notBreaching"

  dimensions = {
    DistributionId = aws_cloudfront_distribution.phase3.id
    Region         = "Global"
  }

  depends_on = [aws_cloudfront_monitoring_subscription.phase3]
}

resource "aws_cloudwatch_metric_alarm" "phase3_errors" {
  alarm_name          = "enpm818n-errorrates-cloudfront"
  alarm_description   = "CloudFront 5xx error rate exceeds 1 percent."
  namespace           = "AWS/CloudFront"
  metric_name         = "5xxErrorRate"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.phase3_alerts.arn]

  dimensions = {
    DistributionId = aws_cloudfront_distribution.phase3.id
    Region         = "Global"
  }
}