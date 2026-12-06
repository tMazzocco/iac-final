# Internal ABL for in app request distribution

resource "aws_lb" "api" {
  name               = "${var.project}-api"
  load_balancer_type = "application"
  internal           = true
  security_groups    = [aws_security_group.alb_internal.id]
  subnets            = aws_subnet.private[*].id

  drop_invalid_header_fields = true

  tags = {
    Name = "${var.project}-api"
  }
}

resource "aws_lb_target_group" "backend" {
  name        = "${var.project}-backend"
  port        = local.backend_port
  protocol    = "HTTP"
  target_type = "instance"
  vpc_id      = aws_vpc.lab.id

  deregistration_delay = 30

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.project}-backend"
  }
}

resource "aws_lb_target_group_attachment" "backend" {
  # One attachment per backend VM.
  count = var.backend_count

  target_group_arn = aws_lb_target_group.backend.arn
  target_id        = aws_instance.backend[count.index].id
  port             = local.backend_port
}

resource "aws_lb_listener" "api" {
  load_balancer_arn = aws_lb.api.arn
  port              = local.backend_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend.arn
  }
}
