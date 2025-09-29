module "vpc" {
  source              = "./modules/vpc-min"
  name_prefix         = var.name_prefix
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidrs = var.public_subnet_cidrs
}

module "s3" {
  source      = "./modules/s3-exports-bucket"
  name_prefix = var.name_prefix
  region      = var.region
}

module "ec2" {
  source               = "./modules/ec2-cloudwatch-agent"
  name_prefix          = var.name_prefix
  subnet_id            = module.vpc.public_subnet_ids[0]
  vpc_id               = module.vpc.vpc_id
  instance_type        = var.instance_type
  key_name             = var.key_name
  cw_agent_config_json = file("${path.module}/modules/ec2-cloudwatch-agent/files/cloudwatch-agent-config.json")
  # optional extra userdata if you want
}

module "exporter" {
  source               = "./modules/lambda-daily-exporter"
  name_prefix          = var.name_prefix
  bucket_name          = module.s3.bucket
  bucket_arn           = module.s3.bucket_arn
  region               = var.region
  schedule_expression  = "cron(5 1 * * ? *)" # 01:05 UTC daily ~ 06:35 IST
  log_groups_to_export = var.log_groups_to_export
  metric_queries       = var.metric_queries
  xray_lookback_hours  = var.xray_lookback_hours
}
