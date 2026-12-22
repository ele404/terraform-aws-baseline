output "vpc_id" {
  description = "The VPC id."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets."
  value       = aws_subnet.private[*].id
}

output "vpc_cidr_block" {
  description = "The VPC CIDR block."
  value       = aws_vpc.this.cidr_block
}
