output "mfa_group_name" {
  description = "The require-MFA group name, or null if it was not created."
  value       = var.create_mfa_group ? aws_iam_group.require_mfa[0].name : null
}

output "password_policy_min_length" {
  description = "The minimum password length that was set."
  value       = aws_iam_account_password_policy.this.minimum_password_length
}
