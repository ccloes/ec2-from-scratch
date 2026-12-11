# ---------------------------------------------------------------------------
# Quest 1 — Terraform
# Builds: VPC -> public subnet -> internet gateway -> route table -> security group
#         -> 1 Linux instance (SSH) + 1 Windows instance (RDP)
# ---------------------------------------------------------------------------

locals {
  prefix = "ec2lab-${var.student}" # namespace: every name starts with this
  tags = {
    Lab     = "ec2-lab"
    Student = var.student
    Method  = "terraform"
  }

  linux_user_data = <<-EOT
    #!/bin/bash
    dnf install -y nginx
    TOKEN=$(curl -s -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
    IID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
    cat > /usr/share/nginx/html/index.html <<HTML
    <h1>It's alive! 🚀</h1>
    <p>Built by <b>${var.student}</b> with <b>Terraform</b> on instance $IID</p>
    HTML
    systemctl enable --now nginx
  EOT
}

# The newest Amazon-maintained AMIs, looked up from public SSM parameters (no hard-coded AMI IDs).
data "aws_ssm_parameter" "linux_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-${var.architecture}"
}

data "aws_ssm_parameter" "windows_ami" {
  name = "/aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base"
}

data "aws_availability_zones" "available" {
  state = "available"
}

# --- Network ---------------------------------------------------------------
resource "aws_vpc" "lab" {
  cidr_block           = "10.42.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${local.prefix}-tf-vpc" }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "${local.prefix}-tf-igw" }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = "10.42.1.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true
  tags                    = { Name = "${local.prefix}-tf-public" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "${local.prefix}-tf-rt" }

  route {
    cidr_block = "0.0.0.0/0" # "anything not local goes to the internet"
    gateway_id = aws_internet_gateway.lab.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "lab" {
  name        = "${local.prefix}-tf-sg"
  description = "SSH, HTTP and RDP from your IP only"
  vpc_id      = aws_vpc.lab.id
  tags        = { Name = "${local.prefix}-tf-sg" }

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_cidr]
  }
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.my_cidr]
  }
  ingress {
    description = "RDP"
    from_port   = 3389
    to_port     = 3389
    protocol    = "tcp"
    cidr_blocks = [var.my_cidr]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- Instances -------------------------------------------------------------
resource "aws_instance" "linux" {
  ami                         = data.aws_ssm_parameter.linux_ami.insecure_value
  instance_type               = var.linux_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.lab.id]
  key_name                    = var.key_name
  associate_public_ip_address = true
  iam_instance_profile        = var.ssm_profile == "" ? null : var.ssm_profile # Session Manager access
  user_data                   = local.linux_user_data

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }
  root_block_device {
    volume_size           = 8
    volume_type           = "gp3"
    delete_on_termination = true
  }
  tags        = { Name = "${local.prefix}-tf-linux", Os = "linux" }
  volume_tags = merge(local.tags, { Name = "${local.prefix}-tf-linux" })

  depends_on = [aws_route_table_association.public] # internet must work before user-data runs dnf
}

resource "aws_instance" "windows" {
  ami                         = data.aws_ssm_parameter.windows_ami.insecure_value
  instance_type               = var.windows_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.lab.id]
  key_name                    = var.key_name # used to encrypt the Administrator password
  associate_public_ip_address = true
  iam_instance_profile        = var.ssm_profile == "" ? null : var.ssm_profile

  metadata_options {
    http_tokens = "required"
  }
  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
  }
  tags        = { Name = "${local.prefix}-tf-windows", Os = "windows" }
  volume_tags = merge(local.tags, { Name = "${local.prefix}-tf-windows" })

  depends_on = [aws_route_table_association.public]
}
