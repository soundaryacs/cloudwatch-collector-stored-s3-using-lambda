locals {
  log_groups_json   = jsonencode(var.log_groups_to_export)
  metric_queries_json = jsonencode(var.metric_queries)
}

data "aws_iam_policy_document" "assume_lambda" {
  statement {
    actions = ["sts:AssumeRole"]
    principals { 
        type = "Service" 
        identifiers = ["lambda.amazonaws.com"] 
        }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${var.name_prefix}-exporter-role"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

data "aws_iam_policy_document" "lambda_policy" {
  statement {
    sid     = "CWLogsWrite"
    actions = ["logs:CreateLogGroup","logs:CreateLogStream","logs:PutLogEvents"]
    resources = ["*"]
  }
  statement {
    sid     = "S3Put"
    actions = ["s3:PutObject","s3:AbortMultipartUpload","s3:ListBucketMultipartUploads","s3:ListBucket"]
    resources = [var.bucket_arn, "${var.bucket_arn}/*"]
  }
  statement {
    sid     = "ExportLogsAndDescribe"
    actions = ["logs:CreateExportTask","logs:DescribeLogGroups","logs:DescribeLogStreams"]
    resources = ["*"]
  }
  statement {
    sid     = "GetMetricData"
    actions = ["cloudwatch:GetMetricData"]
    resources = ["*"]
  }
  statement {
    sid     = "XRayRead"
    actions = ["xray:GetTraceSummaries","xray:BatchGetTraces","xray:GetServiceGraph","xray:GetTraceGraph"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "inline" {
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_policy.json
}

data "archive_file" "zip" {
  type        = "zip"
  source_dir  = "${path.module}/src"
  output_path = "${path.module}/.dist/exporter.zip"
}

resource "aws_lambda_function" "exporter" {
  function_name = "${var.name_prefix}-daily-exporter"
  role          = aws_iam_role.lambda.arn
  handler       = "app.lambda_handler"
  runtime       = "python3.12"
  filename      = data.archive_file.zip.output_path
  timeout       = 900
  memory_size   = 512
  environment {
    variables = {
      BUCKET                = var.bucket_name
      LOG_GROUPS_JSON       = local.log_groups_json
      METRIC_QUERIES_JSON   = local.metric_queries_json
      XRAY_LOOKBACK_HOURS   = tostring(var.xray_lookback_hours)
    }
  }
}

resource "aws_cloudwatch_event_rule" "schedule" {
  name                = "${var.name_prefix}-daily-rule"
  schedule_expression = var.schedule_expression
}

resource "aws_cloudwatch_event_target" "target" {
  rule      = aws_cloudwatch_event_rule.schedule.name
  target_id = "lambda"
  arn       = aws_lambda_function.exporter.arn
}

resource "aws_lambda_permission" "allow_events" {
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.exporter.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.schedule.arn
}

output "lambda_name" {
  value = aws_lambda_function.exporter.function_name
}
