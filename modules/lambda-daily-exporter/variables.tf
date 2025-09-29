variable "name_prefix"  {
    type = string 
    }
variable "bucket_name"  { 
    type = string 
    }
variable "bucket_arn"   { 
    type = string 
    }
variable "region"       { 
    type = string 
    }
variable "schedule_expression"  { 
    type = string 
    }
variable "log_groups_to_export" { 
    type = list(string) 
    }
variable "metric_queries" {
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
variable "xray_lookback_hours" { 
    type = number
    default = 24
}
