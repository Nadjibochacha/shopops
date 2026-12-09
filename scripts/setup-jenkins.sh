#!/usr/bin/env bash
set -euo pipefail

echo "==> 1. Installing Java 17, Git, Docker, and jq..."
sudo dnf update -y
sudo dnf install -y java-17-amazon-corretto-headless git docker jq

sudo systemctl enable --now docker
sudo usermod -aG docker ec2-user

echo "==> 2. Installing Jenkins LTS..."
sudo wget -O /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/redhat-stable/jenkins.repo
sudo rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key
sudo dnf install -y jenkins

sudo usermod -aG docker jenkins
sudo systemctl enable --now jenkins

echo "==> 3. Installing kubectl..."
KUBECTL_VER=$(curl -L -s https://dl.k8s.io/release/stable.txt)
curl -LO "https://dl.k8s.io/release/${KUBECTL_VER}/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
rm -f kubectl

echo "==> 4. Jenkins Initial Admin Password:"
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
echo "==> Access Jenkins at: http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4):8080"
