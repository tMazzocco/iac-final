# Private DNS so the frontend targets a stable name instead of the ALB's
# generated one, which changes on every rebuild.
# Resolution works because the VPC has enable_dns_support and
# enable_dns_hostnames; outside the VPC the name does not resolve at all.

resource "aws_route53_zone" "internal" {
  name    = var.internal_domain
  comment = "Private zone for ${var.project}"

  vpc {
    vpc_id = aws_vpc.lab.id
  }

  tags = {
    Name = var.internal_domain
  }
}

resource "aws_route53_record" "api" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = "api.${var.internal_domain}"
  type    = "A"

  # Alias rather than CNAME: no TTL to manage, and it follows the ALB.
  alias {
    # zone_id here is the ALB's canonical hosted zone, an AWS-owned constant
    # per region, not the zone created above.
    name                   = aws_lb.api.dns_name
    zone_id                = aws_lb.api.zone_id
    evaluate_target_health = true
  }
}
