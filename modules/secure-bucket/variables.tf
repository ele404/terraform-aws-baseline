variable "bucket_name" {
  description = "Globally unique bucket name."
  type        = string
}

variable "versioning" {
  description = "Keep previous versions of objects."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "KMS key ARN for encryption. null uses SSE-S3 (AES256)."
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Allow destroying a non-empty bucket. Only for labs."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to the bucket."
  type        = map(string)
  default     = {}
}


variable "noncurrent_version_expiration_days" {
  description = "Delete old (noncurrent) object versions after this many days. With versioning on and no limit, every old version is kept forever and the bill keeps growing. null keeps them all."
  type        = number
  default     = 90
}
