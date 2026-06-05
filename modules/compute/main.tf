# IAM Role & Instance Profile for S3 Access
resource "aws_iam_role" "minikube" {
  name_prefix = "minikube-on-aws-role-"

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

  tags = var.tags
}

resource "aws_iam_role_policy" "s3_kubeconfig" {
  name_prefix = "s3-kubeconfig-access-"
  role        = aws_iam_role.minikube.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Effect = "Allow"
        Resource = [
          "arn:aws:s3:::${var.s3_bucket_name}",
          "arn:aws:s3:::${var.s3_bucket_name}/*"
        ]
      }
    ]
  })
}

# Attach AWS managed SSM policy so we can troubleshoot using Session Manager if needed
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.minikube.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2" {
  name_prefix = "minikube-on-aws-profile-"
  role        = aws_iam_role.minikube.name
  path        = "/"
}

# SSH Key Pair Generation
resource "tls_private_key" "ssh_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "ssh_key" {
  key_name_prefix = "minikube-key-"
  public_key      = tls_private_key.ssh_key.public_key_openssh
}

resource "local_file" "private_key" {
  content         = tls_private_key.ssh_key.private_key_pem
  filename        = "${path.root}/minikube-key.pem"
  file_permission = "0600"
}

# Security Group for Minikube EC2 Node
resource "aws_security_group" "ec2" {
  name        = "minikube-on-aws-ec2-sg"
  description = "Security group for Minikube EC2 Node"
  vpc_id      = var.vpc_id

  # SSH Access
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Kubernetes API Port (exposed to 0.0.0.0 so local runner can connect)
  ingress {
    from_port   = 8443
    to_port     = 8443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # App Port (NodePort 30080) - Allow from ALB Security Group only
  ingress {
    from_port       = 30080
    to_port         = 30080
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  # Outbound rules
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, {
    Name = "minikube-on-aws-ec2-sg"
  })
}

# Amazon Linux 2023 AMI Data Source
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-kernel-6.1-x86_64"]
  }
}

# EC2 Instance for Minikube
resource "aws_instance" "minikube" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  key_name                    = aws_key_pair.ssh_key.key_name
  vpc_security_group_ids      = [aws_security_group.ec2.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2.name
  associate_public_ip_address = true

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # Render user_data using templatefile
  user_data = templatefile("${path.root}/scripts/user_data.sh", {
    s3_bucket_name = var.s3_bucket_name
    aws_region     = var.aws_region
  })

  tags = merge(var.tags, {
    Name = "minikube-on-aws-ec2"
  })
}
