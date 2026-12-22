variable "minimum_password_length" {
  description = "Minimum IAM password length."
  type        = number
  default     = 14
}

variable "max_password_age" {
  description = "Days before a password must be changed (0 = no expiry)."
  type        = number
  default     = 90
}

variable "password_reuse_prevention" {
  description = "How many previous passwords cannot be reused (24 is the CIS benchmark value and the AWS maximum)."
  type        = number
  default     = 24
}

variable "create_mfa_group" {
  description = "Create an IAM group whose members must use MFA."
  type        = bool
  default     = true
}

variable "mfa_group_name" {
  description = "Name of the require-MFA group."
  type        = string
  default     = "require-mfa"
}
