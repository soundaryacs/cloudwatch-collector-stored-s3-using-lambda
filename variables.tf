variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "name_prefix" {
  description = "Prefix for resources"
  type        = string
  default     = "cw-collector"
}

variable "vpc_cidr" {
  type    = string
  default = "10.50.0.0/16"
}

variable "public_subnet_cidrs" {
  type    = list(string)
  default = ["10.50.1.0/24"]
}

variable "instance_type" {
  type    = string
  default = "t2.medium"
}

variable "key_name" {
  description = "Existing EC2 KeyPair name (optional)"
  type        = string
  default     = null
}

# Which log groups to export daily (yesterday UTC)
variable "log_groups_to_export" {
  description = "CloudWatch Log Group names to export daily"
  type        = list(string)
  default     = ["/var/log/messages", "/aws/amazon-cloudwatch-agent/metrics"]
}

# Which metric queries to pull daily (tunable)
variable "metric_queries" {
  description = <<EOT
List of metric query maps for GetMetricData.
Each item: {
  id          = "m1"
  namespace   = "AWS/EC2"
  metric_name = "CPUUtilization"
  period      = 300
  stat        = "Average"
  dimensions  = { InstanceId = "i-0752ce7d3cd1266f1" } # or leave {} and use searchExpression if you extend Lambda
}
EOT
  type = list(object({
    id          = string
    namespace   = string
    metric_name = string
    period      = number
    stat        = string
    dimensions  = map(string)
  }))

  default = []
}

# Optional: X-Ray sampling time window (hours back from midnight UTC)
variable "xray_lookback_hours" {
  type    = number
  default = 24
}
