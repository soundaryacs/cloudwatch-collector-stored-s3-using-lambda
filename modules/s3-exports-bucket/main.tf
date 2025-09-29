resource "aws_s3_bucket" "this" {
  bucket = "${var.name_prefix}-exports"
}

resource "aws_s3_bucket_versioning" "v" {
  bucket = aws_s3_bucket.this.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "sse" {
  bucket = aws_s3_bucket.this.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "lifecycle" {
  bucket = aws_s3_bucket.this.id
  rule {
    id     = "expire-1y"
    status = "Enabled"
    filter {} # Required in provider v5+: add a filter (empty = whole bucket)
    expiration { days = 365 }
  }
}

# Allow CloudWatch Logs service to export into a prefix 'logs/'
data "aws_caller_identity" "me" {}
data "aws_partition" "p" {}
data "aws_region" "r" {}

resource "aws_s3_bucket_policy" "allow_cwlogs" {
  bucket = aws_s3_bucket.this.id
  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Sid      = "AllowCWLogsExport",
        Effect   = "Allow",
        Principal = {
          Service = "logs.${data.aws_region.r.name}.amazonaws.com"
        },
        Action   = "s3:PutObject",
        Resource = "${aws_s3_bucket.this.arn}/logs/*",
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.me.account_id
          }
        }
      }
    ]
  })
}

output "bucket"     { value = aws_s3_bucket.this.bucket }
output "bucket_arn" { value = aws_s3_bucket.this.arn }
