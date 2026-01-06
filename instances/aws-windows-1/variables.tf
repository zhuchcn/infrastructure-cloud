variable "region" {
  type    = string
  default = "us-east-1"
}

variable "ami" {
  type        = string
  description = "AMI ID for Windows Server (choose a recent Windows Server AMI)"
}

variable "instance_type" {
  type    = string
  default = "t3.medium"
}

variable "key_name" {
  type        = string
  description = "Name of existing EC2 key pair to attach (optional)"
  default     = ""
}

variable "subnet_id" {
  type        = string
  description = "Subnet ID to launch instance into (optional)"
  default     = ""
}

variable "vpc_security_group_ids" {
  type    = list(string)
  default = []
}

variable "allowed_cidr" {
  type        = string
  description = "CIDR allowed to connect to RDP/WinRM (default open to IPv4 internet). Change to your IP range for safety."
  default     = "0.0.0.0/0"
}

variable "enable_ssm" {
  type        = bool
  description = "Whether to create an IAM role/instance profile for SSM (recommended)"
  default     = true
}

variable "s3_bucket_name" {
  type        = string
  description = "(Optional) S3 bucket name the instance should have access to. Leave empty to skip creating S3 policy."
  default     = ""
}
