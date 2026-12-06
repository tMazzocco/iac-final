# EC2 al2023 ships with SSM by default
# 
# Separating the front and back because we are handling the security differently

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

locals {
  ami_id = var.ami_id != "" ? var.ami_id : data.aws_ami.al2023.id
}

# ---------- Frontend ----------

resource "aws_instance" "frontend" {
  count = var.frontend_count

  ami           = local.ami_id
  instance_type = var.instance_type

  subnet_id              = aws_subnet.private[count.index % length(aws_subnet.private)].id
  vpc_security_group_ids = [aws_security_group.frontend.id]
  iam_instance_profile   = aws_iam_instance_profile.instance.name

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  # Limit the CPU ... just in case
  # But might and must be handled project wide on the AWS console
  credit_specification {
    cpu_credits = "standard"
  }

  root_block_device {
    encrypted = true
  }

  tags = {
    Name = "${var.project}-frontend-${count.index + 1}"
    Role = "frontend"
  }

  # Needs the NAT for the configurqtion
  depends_on = [aws_route_table_association.private]
}

# ---------- Back ----------

resource "aws_instance" "backend" {
  count = var.backend_count

  ami           = local.ami_id
  instance_type = var.instance_type

  subnet_id              = aws_subnet.private[count.index % length(aws_subnet.private)].id
  vpc_security_group_ids = [aws_security_group.backend.id]
  iam_instance_profile   = aws_iam_instance_profile.instance.name

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  credit_specification {
    cpu_credits = "standard"
  }

  root_block_device {
    encrypted = true
  }

  tags = {
    Name = "${var.project}-backend-${count.index + 1}"
    Role = "backend"
  }

  depends_on = [aws_route_table_association.private]
}
