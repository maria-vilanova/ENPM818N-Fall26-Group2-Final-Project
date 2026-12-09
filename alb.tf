# Internet-facing Application Load Balancer
resource "aws_lb" "alb" {
  name               = "${local.name_prefix}-alb"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"

  security_groups = [
    aws_security_group.alb_sg.id
  ]

  subnets = aws_subnet.public_subnet[*].id

  enable_deletion_protection = false

  tags = {
    Name = "${local.name_prefix}-alb"
  }

  depends_on = [
    aws_route_table_association.public_association
  ]
}

# Target group for application EC2 instances
resource "aws_lb_target_group" "alb_target_group" {
  name        = "${local.name_prefix}-target-group"
  port        = 80
  protocol    = "HTTP"
  target_type = "instance"
  vpc_id      = aws_vpc.vpc.id

  health_check {
    enabled             = true
    path                = "/health.php"
    protocol            = "HTTP"
    port                = "traffic-port"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = {
    Name = "${local.name_prefix}-target-group"
  }
}

# HTTP listener redirecting traffic to HTTPS
resource "aws_lb_listener" "alb_listener" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      host        = "enpm818n.us.ci"
      port        = "443"
      protocol    = "HTTPS"
      path        = "/#{path}"
      query       = "#{query}"
      status_code = "HTTP_301"
    }
  }

  tags = {
    Name = "${local.name_prefix}-http-listener"
  }
}

# Reference the existing ACM certificate
data "aws_acm_certificate" "alb_certificate" {
  domain      = "enpm818n.us.ci"
  statuses    = ["ISSUED"]
  most_recent = true
}

# HTTPS listener forwarding traffic to application instances
resource "aws_lb_listener" "alb_https_listener" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
  certificate_arn   = data.aws_acm_certificate.alb_certificate.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.alb_target_group.arn

    forward {
      target_group {
        arn    = aws_lb_target_group.alb_target_group.arn
        weight = 1
      }

      stickiness {
        duration = 3600
        enabled  = false
      }
    }
  }
}
