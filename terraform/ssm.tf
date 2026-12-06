# Session Manager
#
# Only one can exist per region, else it will fail

resource "aws_ssm_document" "session_preferences" {
  count = var.manage_session_preferences ? 1 : 0

  name            = "SSM-SessionManagerRunShell"
  document_type   = "Session"
  document_format = "JSON"

  content = jsonencode({
    schemaVersion = "1.0"
    description   = "Session Manager preferences for ${var.project}"
    sessionType   = "Standard_Stream"
    inputs = {
      s3BucketName                = aws_s3_bucket.ssm["session_logs"].id
      s3KeyPrefix                 = "sessions/"
      s3EncryptionEnabled         = true
      cloudWatchLogGroupName      = ""
      cloudWatchEncryptionEnabled = false
      cloudWatchStreamingEnabled  = false
      kmsKeyId                    = ""
      runAsEnabled                = false
      runAsDefaultUser            = ""
      idleSessionTimeout          = "20"
      maxSessionDuration          = ""
      shellProfile = {
        linux   = ""
        windows = ""
      }
    }
  })
}

# Values Ansible needs that are not discoverable from instance tags.
# Published here so no local file or terraform state is required at deploy time:
# Ansible reads them with the amazon.aws.ssm_parameter lookup.
resource "aws_ssm_parameter" "ansible" {
  for_each = {
    ssm_transfer_bucket = aws_s3_bucket.ssm["ssm_transfer"].id
    api_base_url        = "http://${aws_route53_record.api.name}:${local.backend_port}"
  }

  name  = "/${var.project}/ansible/${each.key}"
  type  = "String"
  value = each.value

  tags = {
    Name = "/${var.project}/ansible/${each.key}"
  }
}
