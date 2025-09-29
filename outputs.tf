output "exports_bucket_name" {
  value = module.s3.bucket
}

output "export_lambda_name" {
  value = module.exporter.lambda_name
}

output "ec2_public_ip" {
  value = module.ec2.public_ip
}
