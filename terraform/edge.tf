# --- Edge Layer: Amazon Route 53 + ACM + Amazon CloudFront (Opcional) ---
# Nota: CloudFront exige que el certificado ACM exista en us-east-1 (región por defecto de este proyecto).
# Flujo en 2 pasos cuando usas dominio propio:
#   1) Define domain_name y route53_zone_id -> Terraform crea y valida el certificado ACM.
#   2) Despliega Kubernetes Ingress para obtener el DNS del ALB y pásalo en alb_dns_name -> Terraform crea CloudFront + registro Route 53.

locals {
  enable_custom_domain = var.domain_name != "" && var.route53_zone_id != ""
  enable_cloudfront    = var.alb_dns_name != ""
}

data "aws_cloudfront_cache_policy" "caching_optimized" {
  count = local.enable_cloudfront ? 1 : 0
  name  = "Managed-CachingOptimized"
}

data "aws_cloudfront_cache_policy" "caching_disabled" {
  count = local.enable_cloudfront ? 1 : 0
  name  = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer" {
  count = local.enable_cloudfront ? 1 : 0
  name  = "Managed-AllViewer"
}

resource "aws_acm_certificate" "app" {
  count             = local.enable_custom_domain ? 1 : 0
  domain_name       = var.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "acm_validation" {
  for_each = local.enable_custom_domain ? {
    for dvo in aws_acm_certificate.app[0].domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  } : {}

  zone_id = var.route53_zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = 60
  records = [each.value.record]
}

resource "aws_acm_certificate_validation" "app" {
  count                   = local.enable_custom_domain ? 1 : 0
  certificate_arn         = aws_acm_certificate.app[0].arn
  validation_record_fqdns = [for record in aws_route53_record.acm_validation : record.fqdn]
}

resource "aws_cloudfront_distribution" "app" {
  count = local.enable_cloudfront ? 1 : 0

  enabled         = true
  is_ipv6_enabled = true
  comment         = "CDN CloudFront para ${local.name_prefix}"
  aliases         = local.enable_custom_domain ? [var.domain_name] : []
  price_class     = "PriceClass_100"

  origin {
    domain_name = var.alb_dns_name
    origin_id   = "eks-alb-origin"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only" # Cambia a "https-only" al habilitar TLS en el ALB
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Comportamiento por defecto: Frontend SPA (cacheado en edge)
  default_cache_behavior {
    target_origin_id       = "eks-alb-origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD", "OPTIONS"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    cache_policy_id          = data.aws_cloudfront_cache_policy.caching_optimized[0].id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer[0].id
  }

  # Comportamiento para /api/*: sin caché, reenvía todos los métodos y headers al backend Spring Boot
  ordered_cache_behavior {
    path_pattern           = "/api/*"
    target_origin_id       = "eks-alb-origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    cache_policy_id          = data.aws_cloudfront_cache_policy.caching_disabled[0].id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer[0].id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = local.enable_custom_domain ? null : true
    acm_certificate_arn            = local.enable_custom_domain ? aws_acm_certificate_validation.app[0].certificate_arn : null
    ssl_support_method             = local.enable_custom_domain ? "sni-only" : null
    minimum_protocol_version       = local.enable_custom_domain ? "TLSv1.2_2021" : "TLSv1"
  }
}

resource "aws_route53_record" "app_alias" {
  count = local.enable_custom_domain && local.enable_cloudfront ? 1 : 0

  zone_id = var.route53_zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.app[0].domain_name
    zone_id                = aws_cloudfront_distribution.app[0].hosted_zone_id
    evaluate_target_health = false
  }
}
