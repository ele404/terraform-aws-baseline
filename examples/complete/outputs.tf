output "vpc_id" {
  value = module.network.vpc_id
}

output "private_subnet_ids" {
  value = module.network.private_subnet_ids
}

output "app_server_id" {
  description = "Connect with: aws ssm start-session --target <this>"
  value       = module.app_server.instance_id
}

output "logs_bucket" {
  value = module.logs_bucket.bucket_id
}
