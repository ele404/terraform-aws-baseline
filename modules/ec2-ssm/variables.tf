variable "name" {
  description = "Name for the instance and its role, profile and security group."
  type        = string
}

variable "vpc_id" {
  description = "VPC the instance belongs to."
  type        = string
}

variable "subnet_id" {
  description = "Subnet to launch in (should be a private subnet)."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t3.micro"
}

variable "ami_id" {
  description = "AMI to use. null picks the latest Amazon Linux 2023."
  type        = string
  default     = null
}

variable "root_volume_size" {
  description = "Root volume size in GB."
  type        = number
  default     = 8
}

variable "tags" {
  description = "Tags applied to the resources."
  type        = map(string)
  default     = {}
}
