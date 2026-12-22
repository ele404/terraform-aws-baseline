variable "name" {
  description = "Budget name."
  type        = string
  default     = "monthly-budget"
}

variable "monthly_limit" {
  description = "Monthly budget limit in USD (as a string, e.g. \"10\")."
  type        = string
}

variable "emails" {
  description = "Email addresses that receive the alerts."
  type        = list(string)

  validation {
    condition     = length(var.emails) > 0
    error_message = "Give at least one email address."
  }
}

variable "forecast_threshold_percent" {
  description = "Alert when the forecast exceeds this percent of the limit."
  type        = number
  default     = 80
}

variable "actual_threshold_percent" {
  description = "Alert when actual spend exceeds this percent of the limit."
  type        = number
  default     = 100
}
