# IAM for the 4 VMs

locals {
  instance_role_name = "iac-${var.project}-ec2"
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# Apply policy for the EC2
resource "aws_iam_role" "instance" {
  name               = local.instance_role_name
  description        = "SSM managed instance role for ${var.project} VMs"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# SSM agent
# ssm:UpdateInstanceInformation, ssmmessages:*, ec2messages:* - the agent core.
resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.instance.name
  # Based on AWS arn policy for SSM agents
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "session_buckets" {
  # Ansible file transfer - the instance pulls modules and pushes results
  statement {
    sid       = "AnsibleTransfer"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.ssm["ssm_transfer"].arn}/*"]
  }

  # Logs session for Audit trail
  statement {
    sid       = "SessionLogsWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.ssm["session_logs"].arn}/*"]
  }

  statement {
    sid       = "SessionLogsEncryptionCheck"
    actions   = ["s3:GetEncryptionConfiguration"]
    resources = [aws_s3_bucket.ssm["session_logs"].arn]
  }
}

resource "aws_iam_role_policy" "session_buckets" {
  name   = "session-manager-buckets"
  role   = aws_iam_role.instance.id
  policy = data.aws_iam_policy_document.session_buckets.json
}

resource "aws_iam_instance_profile" "instance" {
  name = local.instance_role_name
  role = aws_iam_role.instance.name
}
