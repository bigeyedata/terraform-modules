locals {
  static_object_path_patterns = [
    "/*.js",
    "/*.jpg",
    "/*.jpeg",
    "/*.gif",
    "/*.css",
    "/*.png",
    "/*.svg",
    "/*.webp",
    "/*.woff2",
  ]
  cloudfront_managed_policy_ids = {
    "Managed-AllViewer"            = "216adef6-5c7f-47e4-b989-5492eafa07d3"
    "Managed-CORS-CustomOrigin"    = "59781a5b-3903-41f3-afcb-af62929ccde1"
    "Managed-CORS-S3Origin"        = "88a5eaf4-2fd4-4709-b370-b4c650ea3fcf"
    "Managed-CORS-With-Preflight"  = "5cc3b908-e619-4b99-88e5-2cf7f45965bd"
    "Managed-CachingOptimized"     = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    "UseOriginCacheControlHeaders" = "83da9c7e-98b4-4e11-a168-04f0df8e2c65"
  }
  static_asset_target_origin_id = var.cloudfront_static_asset_serve_from_s3 ? "s3-static-assets" : "bigeye"
  cloudfront_ordered_cache_behavior_defaults = {
    target_origin_id           = local.static_asset_target_origin_id
    cache_policy_id            = local.cloudfront_managed_policy_ids["Managed-CachingOptimized"]
    origin_request_policy_id   = local.cloudfront_managed_policy_ids[var.cloudfront_static_asset_serve_from_s3 ? "Managed-CORS-S3Origin" : "Managed-CORS-CustomOrigin"]
    response_headers_policy_id = local.cloudfront_managed_policy_ids["Managed-CORS-With-Preflight"]
    viewer_protocol_policy     = "redirect-to-https"
    compress                   = true
    use_forwarded_values       = false
    allowed_methods            = ["GET", "HEAD", "OPTIONS"]
    cached_methods             = ["GET", "HEAD", "OPTIONS"]
  }
  cloudfront_ordered_cache_behavior = [
    for path_pattern in local.static_object_path_patterns : merge(
      { path_pattern = path_pattern }, local.cloudfront_ordered_cache_behavior_defaults
    )
  ]
}

resource "aws_cloudfront_origin_access_control" "static_assets" {
  count = var.cloudfront_enabled && var.cloudfront_static_asset_serve_from_s3 ? 1 : 0

  name                              = "${local.name}-static-assets"
  description                       = "OAC for ${local.name} static assets bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_s3_bucket_policy" "static_assets_cloudfront_read" {
  count = var.cloudfront_enabled && var.cloudfront_static_asset_serve_from_s3 ? 1 : 0

  bucket = module.s3_buckets["static-assets"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudFrontReadViaOAC"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = "s3:GetObject"
        Resource  = "${module.s3_buckets["static-assets"].arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = module.cloudfront[0].cloudfront_distribution_arn
          }
        }
      },
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [module.s3_buckets["static-assets"].arn, "${module.s3_buckets["static-assets"].arn}/*"]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      },
    ]
  })
}

resource "aws_s3_bucket_cors_configuration" "static_assets" {
  count = var.cloudfront_enabled && var.cloudfront_static_asset_serve_from_s3 ? 1 : 0

  bucket = module.s3_buckets["static-assets"].id

  cors_rule {
    allowed_methods = ["GET", "HEAD"]
    allowed_origins = ["*"]
    allowed_headers = ["*"]
    max_age_seconds = 3000
  }
}

module "cloudfront" {
  count   = var.cloudfront_enabled ? 1 : 0
  source  = "terraform-aws-modules/cloudfront/aws"
  version = "5.2.0"

  aliases             = [local.static_asset_dns_name]
  comment             = local.name
  enabled             = true
  is_ipv6_enabled     = true
  price_class         = "PriceClass_All"
  http_version        = "http2and3"
  wait_for_deployment = true
  logging_config = var.cloudfront_logging_bucket != "" ? {
    bucket = var.cloudfront_logging_bucket
    prefix = "bigeye.com"
  } : {}

  origin = merge(
    {
      bigeye = {
        domain_name         = local.vanity_dns_name
        connection_attempts = 3
        connection_timeout  = 10
        custom_origin_config = {
          http_port                = 80
          https_port               = 443
          origin_keepalive_timeout = 5
          origin_protocol_policy   = "https-only"
          origin_read_timeout      = var.cloudfront_origin_read_timeout
          origin_ssl_protocols     = ["TLSv1.2"]
        }
      }
    },
    var.cloudfront_static_asset_serve_from_s3 ? {
      s3-static-assets = {
        domain_name              = module.s3_buckets["static-assets"].bucket_regional_domain_name
        origin_access_control_id = aws_cloudfront_origin_access_control.static_assets[0].id
      }
    } : {}
  )

  ordered_cache_behavior = local.cloudfront_ordered_cache_behavior

  default_cache_behavior = {
    target_origin_id         = "bigeye"
    viewer_protocol_policy   = "redirect-to-https"
    compress                 = var.cloudfront_compression_enabled
    use_forwarded_values     = false
    cache_policy_id          = local.cloudfront_managed_policy_ids["UseOriginCacheControlHeaders"]
    origin_request_policy_id = local.cloudfront_managed_policy_ids["Managed-AllViewer"]

    allowed_methods = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods  = ["GET", "HEAD", "OPTIONS"]
  }

  viewer_certificate = {
    cloudfront_default_certificate = false
    acm_certificate_arn            = var.cloudfront_acm_certificate_arn
    minimum_protocol_version       = "TLSv1.2_2021"
    ssl_support_method             = "sni-only"
  }
}
