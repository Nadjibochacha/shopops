data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_iam_instance_profile" "lab" {
  name = "LabInstanceProfile"
}

resource "aws_security_group" "jenkins" {
  name        = "shopops-jenkins-sg"
  description = "Restrict SSH (22) and Jenkins UI/Webhook (8080) inbound access"
  vpc_id      = aws_vpc.shopops.id

  ingress {
    description = "SSH access from trusted CIDR"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.eks_api_public_access_cidrs
  }

  ingress {
    description = "Jenkins Web UI and GitHub Webhook"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = concat(var.eks_api_public_access_cidrs, ["140.82.112.0/20", "192.30.252.0/22"])
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "shopops-jenkins-sg"
    Project = "ShopOps"
  }
}

resource "aws_instance" "jenkins" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t3.small"
  subnet_id              = aws_subnet.public[0].id
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  iam_instance_profile   = data.aws_iam_instance_profile.lab.name

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail

    dnf update -y
    dnf install -y java-17-amazon-corretto-headless git docker jq tar gzip

    # Enable Docker
    systemctl enable --now docker
    usermod -aG docker ec2-user

    # Install AWS CLI v2 (ensure latest)
    if ! command -v aws >/dev/null 2>&1; then
      curl -s "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
      unzip -q /tmp/awscliv2.zip -d /tmp
      /tmp/aws/install
      rm -rf /tmp/aws /tmp/awscliv2.zip
    fi

    # Install kubectl
    KUBECTL_VER=$(curl -L -s https://dl.k8s.io/release/stable.txt)
    curl -LO "https://dl.k8s.io/release/$${KUBECTL_VER}/bin/linux/amd64/kubectl"
    install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
    rm -f kubectl

    # Install Trivy container vulnerability scanner
    TRIVY_VER="0.58.1"
    curl -sSL "https://github.com/aquasecurity/trivy/releases/download/v$${TRIVY_VER}/trivy_$${TRIVY_VER}_Linux-64bit.tar.gz" -o /tmp/trivy.tar.gz
    tar -xzf /tmp/trivy.tar.gz -C /usr/local/bin trivy
    rm -f /tmp/trivy.tar.gz

    # Install Jenkins LTS
    wget -O /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/redhat-stable/jenkins.repo
    rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key
    dnf install -y jenkins

    usermod -aG docker jenkins
    systemctl enable --now jenkins
  EOF

  tags = {
    Name    = "shopops-jenkins"
    Project = "ShopOps"
  }
}

output "jenkins_public_ip" {
  description = "Public IPv4 address of the Jenkins CI/CD server"
  value       = aws_instance.jenkins.public_ip
}

output "jenkins_url" {
  description = "Jenkins Web UI and GitHub Webhook endpoint URL"
  value       = "http://${aws_instance.jenkins.public_ip}:8080"
}

output "github_webhook_url" {
  description = "Payload URL to configure in GitHub Repository -> Settings -> Webhooks"
  value       = "http://${aws_instance.jenkins.public_ip}:8080/github-webhook/"
}
