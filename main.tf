provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "campusbites"
      ManagedBy = "terraform"
      
    }
  }
}

# ---------- Networking: use the account's default VPC ----------
data "aws_vpc" "default" {
  default = true
}

# The server goes into one of the default subnets. You can pin a subnet or an availability zone in
# terraform.tfvars if AWS says the instance type is not offered in the zone it picked.
data "aws_subnets" "default" {
  count = var.subnet_id == null ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }

  dynamic "filter" {
    for_each = var.availability_zone == null ? [] : [var.availability_zone]
    content {
      name   = "availability-zone"
      values = [filter.value]
    }
  }
}

# Latest Ubuntu 24.04 image from Canonical (skipped if you set ami_id yourself)
data "aws_ami" "ubuntu" {
  count       = var.ami_id == null ? 1 : 0
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  subnet_id = var.subnet_id != null ? var.subnet_id : data.aws_subnets.default[0].ids[0]
  ami_id    = var.ami_id != null ? var.ami_id : data.aws_ami.ubuntu[0].id
}

# ---------- Firewall ----------
resource "aws_security_group" "server" {
  name_prefix = "campusbites-"
  description = "CampusBites server: web traffic and SSH"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP (app, Argo CD and Grafana through the ingress)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.ssh_allowed_cidrs
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_key_pair" "deployer" {
  key_name_prefix = "campusbites-"
  public_key      = var.ssh_public_key
}

# A fixed public address, so the app URLs stay the same if the server restarts
resource "aws_eip" "server" {
  domain = "vpc"
}

# ---------- Secrets: generated here, injected into the cluster, never stored in Git ----------
resource "random_password" "dev_postgres" {
  length  = 24
  special = false
}

resource "random_password" "prod_postgres" {
  length  = 24
  special = false
}

resource "random_password" "dev_jwt" {
  length  = 48
  special = false
}

resource "random_password" "prod_jwt" {
  length  = 48
  special = false
}

# ---------- The server ----------
resource "aws_instance" "server" {
  ami                    = local.ami_id
  instance_type          = var.instance_type
  subnet_id              = local.subnet_id
  vpc_security_group_ids = [aws_security_group.server.id]
  key_name               = aws_key_pair.deployer.key_name

  user_data = templatefile("${path.module}/bootstrap.sh.tftpl", {
    k3s_version          = var.k3s_version
    argocd_version       = var.argocd_version
    config_repo_url      = var.config_repo_url
    config_repo_revision = var.config_repo_revision
    server_ip            = aws_eip.server.public_ip
    admin_password       = var.admin_password
    dev_postgres         = random_password.dev_postgres.result
    prod_postgres        = random_password.prod_postgres.result
    dev_jwt              = random_password.dev_jwt.result
    prod_jwt             = random_password.prod_jwt.result
  })

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.volume_size_gb
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "campusbites-server"
  }

  lifecycle {
    # Changing the bootstrap script later must not restart or rebuild a running server
    ignore_changes = [user_data, ami]
  }
}

resource "aws_eip_association" "server" {
  instance_id   = aws_instance.server.id
  allocation_id = aws_eip.server.id
}
