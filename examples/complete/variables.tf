variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-west-1"
}

variable "project" {
  description = "Name prefix for all resources."
  type        = string
  default     = "baseline-lab"
}

variable "bucket_suffix" {
  description = "A suffix to make the bucket name globally unique (e.g. your account id or initials)."
  type        = string
}

variable "monthly_budget" {
  description = "Monthly budget limit in USD."
  type        = string
  default     = "10"
}

variable "budget_emails" {
  description = "Email addresses for the budget alerts."
  type        = list(string)
}
