# Application Load Balancer security group
resource "aws_security_group" "alb_sg" {
  name        = "${local.name_prefix}-alb-sg"
  description = "Security group for the Application Load Balancer"
  vpc_id      = aws_vpc.vpc.id

  tags = {
    Name = "${local.name_prefix}-alb-sg"
  }
}

# Application EC2 security group
resource "aws_security_group" "app_sg" {
  name        = "${local.name_prefix}-app-sg"
  description = "Security group for application EC2 instances"
  vpc_id      = aws_vpc.vpc.id

  tags = {
    Name = "${local.name_prefix}-app-sg"
  }
}

# Database security group
resource "aws_security_group" "database_sg" {
  name        = "${local.name_prefix}-database-sg"
  description = "Security group for the RDS MySQL database"
  vpc_id      = aws_vpc.vpc.id

  tags = {
    Name = "${local.name_prefix}-database-sg"
  }
}

# Allow inbound HTTP traffic to the ALB
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb_sg.id
  description       = "Allow public HTTP traffic"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"

  tags = {
    Name = "${local.name_prefix}-alb-http-in"
  }
}

# Allow ALB outbound traffic to application instances
resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb_sg.id
  referenced_security_group_id = aws_security_group.app_sg.id
  description                  = "Allow HTTP traffic to application instances"
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"

  tags = {
    Name = "${local.name_prefix}-alb-to-app"
  }
}

# Allow application instances to receive HTTP traffic from ALB
resource "aws_vpc_security_group_ingress_rule" "app_http" {
  security_group_id            = aws_security_group.app_sg.id
  referenced_security_group_id = aws_security_group.alb_sg.id
  description                  = "Allow HTTP traffic from the ALB"
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"

  tags = {
    Name = "${local.name_prefix}-app-http-in"
  }
}

# Allow application instances to establish outbound connections
resource "aws_vpc_security_group_egress_rule" "app_outbound" {
  security_group_id = aws_security_group.app_sg.id
  description       = "Allow outbound application and management traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"

  tags = {
    Name = "${local.name_prefix}-app-outbound"
  }
}

# Allow MySQL connections from application instances
resource "aws_vpc_security_group_ingress_rule" "database_mysql" {
  security_group_id            = aws_security_group.database_sg.id
  referenced_security_group_id = aws_security_group.app_sg.id
  description                  = "Allow MySQL traffic from application instances"
  from_port                    = 3306
  to_port                      = 3306
  ip_protocol                  = "tcp"

  tags = {
    Name = "${local.name_prefix}-database-mysql-in"
  }
}

# Allow inbound HTTPS traffic to the ALB
resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.alb_sg.id
  description       = "Allow public HTTPS traffic"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"

  tags = {
    Name = "${local.name_prefix}-alb-https-in"
  }
}
