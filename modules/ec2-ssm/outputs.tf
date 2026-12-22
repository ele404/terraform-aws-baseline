output "instance_id" {
  description = "The instance id. Connect with: aws ssm start-session --target <id>"
  value       = aws_instance.this.id
}

output "private_ip" {
  description = "The instance's private IP."
  value       = aws_instance.this.private_ip
}

output "security_group_id" {
  description = "The instance's security group id."
  value       = aws_security_group.this.id
}

output "role_name" {
  description = "The instance role name."
  value       = aws_iam_role.this.name
}
