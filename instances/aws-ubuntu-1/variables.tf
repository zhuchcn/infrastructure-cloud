variable "region" {
  type    = string
  default = "us-east-1"
}

variable "ami" {
  type        = string
  description = "AMI ID for Ubuntu Server (choose a recent Ubuntu 22.04 or 24.04 AMI)"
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
  description = "CIDR allowed to connect to SSH (default open to IPv4 internet). Change to your IP range for safety."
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

variable "ssh_public_key_path" {
  type        = string
  description = "(Optional) Path to SSH public key file to add to user (e.g., ~/.ssh/id_rsa.pub). Leave empty to skip SSH key setup."
  default     = ""
}

variable "username" {
  type        = string
  description = "Username to create on the instance for SSH access"
  default     = "ubuntu"
}
