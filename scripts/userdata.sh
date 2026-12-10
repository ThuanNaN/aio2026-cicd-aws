#!/bin/bash
set -e

apt-get update -y
apt-get install -y curl unzip

# Docker
curl -fsSL https://get.docker.com | sh
systemctl enable --now docker
usermod -aG docker ubuntu

# AWS CLI v2
ARCH=$(uname -m)   # x86_64 hoặc aarch64
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${ARCH}.zip" -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp
/tmp/aws/install