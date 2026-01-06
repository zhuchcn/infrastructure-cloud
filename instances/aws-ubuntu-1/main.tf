data "aws_vpc" "default" {
  default = true
}

data "aws_subnet" "selected" {
  count = length(var.subnet_id) > 0 ? 1 : 0
  id    = var.subnet_id
}

resource "aws_security_group" "ubuntu" {
  name        = "aws-ubuntu-1-sg"
  description = "Security group for aws-ubuntu-1"
  vpc_id      = length(var.subnet_id) > 0 ? data.aws_subnet.selected[0].vpc_id : data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "aws-ubuntu-1-sg"
  }
}

resource "aws_iam_role" "ssm" {
  count = var.enable_ssm ? 1 : 0
  name  = "aws-ubuntu-1-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ssm_attach" {
  count      = var.enable_ssm ? 1 : 0
  role       = aws_iam_role.ssm[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# IAM policy granting the instance access to a specific S3 bucket (created only if s3_bucket_name provided)
resource "aws_iam_policy" "s3_instance_policy" {
  count = length(var.s3_bucket_name) > 0 ? 1 : 0
  name  = "aws-ubuntu-1-s3-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "AllowListBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = [format("arn:aws:s3:::%s", var.s3_bucket_name)]
      },
      {
        Sid      = "AllowObjectActions"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = [format("arn:aws:s3:::%s/*", var.s3_bucket_name)]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach_s3" {
  count      = (var.enable_ssm && length(var.s3_bucket_name) > 0) ? 1 : 0
  role       = aws_iam_role.ssm[0].name
  policy_arn = aws_iam_policy.s3_instance_policy[0].arn
}

resource "aws_iam_instance_profile" "ssm" {
  count = var.enable_ssm ? 1 : 0
  name  = "aws-ubuntu-1-ssm-profile"
  role  = aws_iam_role.ssm[0].name
}

resource "aws_instance" "ubuntu" {
  ami                    = var.ami
  instance_type          = var.instance_type
  key_name               = length(var.key_name) > 0 ? var.key_name : null
  subnet_id              = length(var.subnet_id) > 0 ? var.subnet_id : null
  vpc_security_group_ids = length(var.vpc_security_group_ids) > 0 ? var.vpc_security_group_ids : [aws_security_group.ubuntu.id]

  iam_instance_profile = var.enable_ssm ? aws_iam_instance_profile.ssm[0].name : null

  user_data = templatefile("${path.module}/userdata.sh.tpl", {
    s3_bucket_name = var.s3_bucket_name
    ssh_public_key = length(var.ssh_public_key_path) > 0 ? file(var.ssh_public_key_path) : ""
    username       = var.username
  })

  tags = {
    Name = "aws-ubuntu-1"
    Role = "example-ubuntu"
  }
}
