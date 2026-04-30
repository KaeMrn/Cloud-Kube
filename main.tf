# ─────────────────────────────────────────────
# AMI Ubuntu 22.04 LTS (récupérée automatiquement)
# ─────────────────────────────────────────────
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical (Ubuntu officiel)

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ─────────────────────────────────────────────
# Clé SSH (utilise ta clé locale)
# ─────────────────────────────────────────────
resource "aws_key_pair" "kubequest" {
  key_name   = "kubequest-key"
  public_key = var.public_key

  tags = {
    Project = "kubequest"
  }
}

# ─────────────────────────────────────────────
# Security Group — règles de pare-feu
# ─────────────────────────────────────────────
resource "aws_security_group" "kubequest" {
  name        = "kubequest-sg"
  description = "Security group pour le cluster KubeQuest"

  # SSH depuis n'importe où (pour accès depuis la machine locale)
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTP — ingress controller + dashboards
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS
  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Kubernetes API Server (pour kubectl depuis ta machine)
  ingress {
    description = "Kubernetes API"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # NodePort range (services exposés via NodePort)
  ingress {
    description = "NodePort services"
    from_port   = 30000
    to_port     = 32767
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Tout le trafic interne entre les 4 machines (self-referencing)
  ingress {
    description = "Trafic interne entre noeuds"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  # Tout le trafic sortant autorisé
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "kubequest-sg"
    Project = "kubequest"
  }
}

# ─────────────────────────────────────────────
# EC2 — kube-1 (control plane + worker)
# ─────────────────────────────────────────────
resource "aws_instance" "kube1" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type_kube
  key_name                    = aws_key_pair.kubequest.key_name
  vpc_security_group_ids      = [aws_security_group.kubequest.id]
  associate_public_ip_address = true

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_size = 20 # GB
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    hostnamectl set-hostname kube-1
    apt-get update -y
    apt-get install -y curl wget apt-transport-https
  EOF

  lifecycle {
    ignore_changes = [ami, user_data]
  }

  tags = {
    Name    = "kube-1"
    Role    = "control-plane"
    Project = "kubequest"
  }
}

# ─────────────────────────────────────────────
# EC2 — kube-2 (worker)
# ─────────────────────────────────────────────
resource "aws_instance" "kube2" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type_kube2
  key_name                    = aws_key_pair.kubequest.key_name
  vpc_security_group_ids      = [aws_security_group.kubequest.id]
  associate_public_ip_address = true

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    hostnamectl set-hostname kube-2
    apt-get update -y
    apt-get install -y curl wget apt-transport-https
  EOF

  lifecycle {
    ignore_changes = [ami, user_data]
  }

  tags = {
    Name    = "kube-2"
    Role    = "worker"
    Project = "kubequest"
  }
}

# ─────────────────────────────────────────────
# EC2 — ingress (nginx ingress controller)
# ─────────────────────────────────────────────
resource "aws_instance" "ingress" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type_small
  key_name                    = aws_key_pair.kubequest.key_name
  vpc_security_group_ids      = [aws_security_group.kubequest.id]
  associate_public_ip_address = true

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_size = 15
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    hostnamectl set-hostname ingress
    apt-get update -y
    apt-get install -y curl wget apt-transport-https
  EOF

  lifecycle {
    ignore_changes = [ami, user_data]
  }

  tags = {
    Name    = "ingress"
    Role    = "ingress"
    Project = "kubequest"
  }
}

# ─────────────────────────────────────────────
# EC2 — monitoring (Prometheus + Grafana + Loki)
# ─────────────────────────────────────────────
resource "aws_instance" "monitoring" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type_small
  key_name                    = aws_key_pair.kubequest.key_name
  vpc_security_group_ids      = [aws_security_group.kubequest.id]
  associate_public_ip_address = true

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
  }

  root_block_device {
    volume_size = 30 # Plus grand : Prometheus + Loki stockent des données
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    hostnamectl set-hostname monitoring
    apt-get update -y
    apt-get install -y curl wget apt-transport-https
  EOF

  lifecycle {
    ignore_changes = [ami, user_data]
  }

  tags = {
    Name    = "monitoring"
    Role    = "monitoring"
    Project = "kubequest"
  }
}
