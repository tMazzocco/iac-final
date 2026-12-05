# ---------- Entry points ----------

output "alb_dns_name" {
  description = "Public DNS name of the load balancer"
  value       = aws_lb.web.dns_name
}

output "app_url" {
  description = "Entry URL"
  value       = var.enable_https ? "https://${var.domain_name}" : "http://${aws_lb.web.dns_name}"
}

output "api_internal_url" {
  description = "API base URL for the frontend; resolves only inside the VPC"
  value       = "http://${aws_route53_record.api.name}:${local.backend_port}"
}

# ---------- Instances ----------
# Ids are the targets of: aws ssm start-session --target <id>

output "frontend_instance_ids" {
  description = "Frontend instance ids"
  value       = aws_instance.frontend[*].id
}

output "backend_instance_ids" {
  description = "Backend instance ids"
  value       = aws_instance.backend[*].id
}

# ---------- Session Manager ----------

output "ssm_transfer_bucket" {
  description = "Value for ansible_aws_ssm_bucket_name"
  value       = aws_s3_bucket.ssm["ssm_transfer"].id
}

output "session_logs_bucket" {
  description = "Where Session Manager transcripts land"
  value       = aws_s3_bucket.ssm["session_logs"].id
}

# ---------- HTTPS ----------

output "acm_validation_records" {
  description = "CNAME(s) to create at the DNS provider when enable_https is on"
  value = var.enable_https ? [
    for o in aws_acm_certificate.web[0].domain_validation_options : {
      name  = o.resource_record_name
      type  = o.resource_record_type
      value = o.resource_record_value
    }
  ] : []
}
