locals {
  phase3_assets = {
    "assets/css/bootstrap.css"      = "text/css"
    "assets/css/main.css"           = "text/css"
    "assets/js/bootstrap.bundle.js" = "text/javascript"
  }
}

resource "aws_s3_bucket" "phase3_assets" {
  bucket = "enpm818n-group2-static-417455310242"
}

resource "aws_s3_bucket_public_access_block" "phase3_assets" {
  bucket = aws_s3_bucket.phase3_assets.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "phase3_assets" {
  for_each = local.phase3_assets

  bucket       = aws_s3_bucket.phase3_assets.id
  key          = each.key
  source       = "${path.module}/phase3-assets/${each.key}"
  source_hash  = filemd5("${path.module}/phase3-assets/${each.key}")
  content_type = each.value
}

resource "aws_cloudfront_origin_access_control" "phase3_assets" {
  name                              = "enpm818n-group2-static-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "phase3" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = "enpm818n-group2-storefront"

  origin {
    domain_name              = aws_s3_bucket.phase3_assets.bucket_regional_domain_name
    origin_id                = "phase3-static"
    origin_access_control_id = aws_cloudfront_origin_access_control.phase3_assets.id
  }

  origin {
    domain_name = "enpm818n.us.ci"
    origin_id   = "phase3-storefront"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id       = "phase3-storefront"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    # CachingDisabled and AllViewerExceptHostHeader.
    # Keep application cookies and use the origin hostname for the Host header.
    cache_policy_id          = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"
  }

  dynamic "ordered_cache_behavior" {
    for_each = local.phase3_assets

    content {
      path_pattern           = "/${ordered_cache_behavior.key}"
      target_origin_id       = "phase3-static"
      viewer_protocol_policy = "redirect-to-https"
      allowed_methods        = ["GET", "HEAD"]
      cached_methods         = ["GET", "HEAD"]
      compress               = true

      # AWS-managed CachingOptimized policy.
      cache_policy_id = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = {
    Name = "enpm818n-group2-storefront"
  }
}

data "aws_iam_policy_document" "phase3_assets" {
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.phase3_assets.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.phase3.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "phase3_assets" {
  bucket = aws_s3_bucket.phase3_assets.id
  policy = data.aws_iam_policy_document.phase3_assets.json

  depends_on = [aws_s3_bucket_public_access_block.phase3_assets]
}

resource "aws_cloudfront_cache_policy" "phase3_public_catalog" {
  name        = "enpm818n-group2-public-catalog"
  min_ttl     = 0
  default_ttl = 30
  max_ttl     = 60

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true

    cookies_config {
      cookie_behavior = "none"
    }

    headers_config {
      header_behavior = "none"
    }

    query_strings_config {
      query_string_behavior = "all"
    }
  }
}

output "phase3_cloudfront_url" {
  value = "https://${aws_cloudfront_distribution.phase3.domain_name}"
}

output "phase3_distribution_id" {
  value = aws_cloudfront_distribution.phase3.id
}

output "phase3_static_bucket" {
  value = aws_s3_bucket.phase3_assets.id
}
