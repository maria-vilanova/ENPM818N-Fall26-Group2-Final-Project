# CloudWatch log group for AWS WAF request logging
resource "aws_cloudwatch_log_group" "waf_logs" {
  name              = "aws-waf-logs-enpm818n"
  retention_in_days = 7

  tags = {
    Name = "enpm818n-waf-logs"
  }
}

# Regional Web ACL protecting the application
resource "aws_wafv2_web_acl" "waf" {
  name        = "enpm818n-waf"
  description = "Web application firewall protecting the ENPM818N e-commerce application and Application Load Balancer."
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  # AWS managed common security rules
  rule {
    name     = "AWS-AWSManagedRulesCommonRuleSet"
    priority = 0

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesCommonRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # AWS managed SQL injection protection
  rule {
    name     = "AWS-AWSManagedRulesSQLiRuleSet"
    priority = 1

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesSQLiRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesSQLiRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # Rate limiting by source IP address
  rule {
    name     = "enpm818n-rate-limit"
    priority = 2

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit                 = 2000
        aggregate_key_type    = "IP"
        evaluation_window_sec = 300
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "enpm818n-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "enpm818n-waf"
    sampled_requests_enabled   = true
  }
}

# Associate the Web ACL with the Application Load Balancer
resource "aws_wafv2_web_acl_association" "waf_alb" {
  resource_arn = aws_lb.alb.arn
  web_acl_arn  = aws_wafv2_web_acl.waf.arn
}

# Enable AWS WAF request logging to CloudWatch
resource "aws_wafv2_web_acl_logging_configuration" "waf_logging" {
  resource_arn            = aws_wafv2_web_acl.waf.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf_logs.arn]
}
