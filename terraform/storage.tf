#ssm_transfer : Ansible's file transfer channel. The aws_ssm connection plugin has no scp; every module push goes 
#               container -> S3 -pull-> instance.
#               Objects are useless after the run: 1 day.
#session_logs : audit trail of openned sessions

data "aws_caller_identity" "current" {}

locals {
  buckets = {
    ssm_transfer = {
      # Account id suffix: bucket names are global across all AWS accounts.
      name        = "${var.project}-ssm-transfer-${data.aws_caller_identity.current.account_id}"
      expire_days = 1
    }
    session_logs = {
      name        = "${var.project}-session-logs-${data.aws_caller_identity.current.account_id}"
      expire_days = var.session_log_retention_days
    }
  }
}

resource "aws_s3_bucket" "ssm" {
  for_each = local.buckets

  bucket = each.value.name

  # Ability to force the destroy - on a lab it's ok
  force_destroy = true

  tags = {
    Name = each.value.name
  }
}

# Block all public access
resource "aws_s3_bucket_public_access_block" "ssm" {
  for_each = aws_s3_bucket.ssm

  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Let AWS handle data encryption 
resource "aws_s3_bucket_server_side_encryption_configuration" "ssm" {
  for_each = aws_s3_bucket.ssm

  bucket = each.value.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "ssm" {
  for_each = aws_s3_bucket.ssm

  bucket = each.value.id

  rule {
    id     = "expire"
    status = "Enabled"

    filter {}

    expiration {
      days = local.buckets[each.key].expire_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

# Block any HTTP request ; allow only HTTPS
data "aws_iam_policy_document" "tls_only" {
  for_each = aws_s3_bucket.ssm

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    resources = [
      each.value.arn,
      "${each.value.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "ssm" {
  for_each = aws_s3_bucket.ssm

  bucket = each.value.id
  policy = data.aws_iam_policy_document.tls_only[each.key].json

  # S3 rejects a bucket policy while the public access block is being written.
  depends_on = [aws_s3_bucket_public_access_block.ssm]
}
