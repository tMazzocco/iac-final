locals {
  http_port     = 80
  frontend_port = 3000
  backend_port  = 8080
}

# ---------- Frontend ALB ----------

resource "aws_security_group" "alb" {
  name        = "${var.project}-alb"
  description = "Public entry point; HTTP/HTTPS from the internet"
  vpc_id      = aws_vpc.lab.id

  tags = {
    Name = "${var.project}-alb"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http_in" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from anywhere"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port   = local.http_port
  to_port     = local.http_port
}

# Disabled until we can have a domain
resource "aws_vpc_security_group_ingress_rule" "alb_https_in" {
  count = var.enable_https ? 1 : 0

  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from anywhere"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}

resource "aws_vpc_security_group_egress_rule" "alb_to_frontend" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP to the frontend instances only"

  referenced_security_group_id = aws_security_group.frontend.id
  ip_protocol                  = "tcp"
  from_port                    = local.frontend_port
  to_port                      = local.frontend_port
}

# ---------- Frontend ----------

resource "aws_security_group" "frontend" {
  name        = "${var.project}-frontend"
  description = "Web tier; HTTP from the ALB only, no admin ingress (SSM)"
  vpc_id      = aws_vpc.lab.id

  tags = {
    Name = "${var.project}-frontend"
  }
}

resource "aws_vpc_security_group_ingress_rule" "frontend_http_from_alb" {
  security_group_id = aws_security_group.frontend.id
  description       = "HTTP from the ALB, including health checks"

  # Group reference, not a CIDR: survives any ALB IP change.
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = local.frontend_port
  to_port                      = local.frontend_port
}

resource "aws_vpc_security_group_egress_rule" "frontend_out" {
  security_group_id = aws_security_group.frontend.id
  description       = "All outbound via the NAT gateway, incl. SSM agent on 443"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"
}

# ---------- Internal ALB ----------
# Private load balancer for internal request distribution
# Overkill for this app but most correct approach to defend

resource "aws_security_group" "alb_internal" {
  name        = "${var.project}-alb-internal"
  description = "Internal API entry point; reachable from the frontend only"
  vpc_id      = aws_vpc.lab.id

  tags = {
    Name = "${var.project}-alb-internal"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_internal_from_frontend" {
  security_group_id = aws_security_group.alb_internal.id
  description       = "API port from the frontend instances"

  referenced_security_group_id = aws_security_group.frontend.id
  ip_protocol                  = "tcp"
  from_port                    = local.backend_port
  to_port                      = local.backend_port
}

resource "aws_vpc_security_group_egress_rule" "alb_internal_to_backend" {
  security_group_id = aws_security_group.alb_internal.id
  description       = "API port to the backend instances only"

  referenced_security_group_id = aws_security_group.backend.id
  ip_protocol                  = "tcp"
  from_port                    = local.backend_port
  to_port                      = local.backend_port
}

# ---------- Backend ----------

resource "aws_security_group" "backend" {
  name        = "${var.project}-backend"
  description = "App tier; reachable from the internal ALB only, no admin ingress (SSM)"
  vpc_id      = aws_vpc.lab.id

  tags = {
    Name = "${var.project}-backend"
  }
}

resource "aws_vpc_security_group_ingress_rule" "backend_app_from_alb_internal" {
  security_group_id = aws_security_group.backend.id
  description       = "API port from the internal ALB, including health checks"

  # Only the internal ALB: the frontend itself cannot bypass it.
  referenced_security_group_id = aws_security_group.alb_internal.id
  ip_protocol                  = "tcp"
  from_port                    = local.backend_port
  to_port                      = local.backend_port
}

resource "aws_vpc_security_group_egress_rule" "backend_out" {
  security_group_id = aws_security_group.backend.id
  description       = "All outbound via the NAT gateway, incl. SSM agent on 443"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"
}
