#!/usr/bin/env bash
# Runs on the aws-ops VM. Installs AWS CLI v2, jq, and Stratus Red Team.
# Credentials are configured separately with aws configure (secret never leaves the operator).
set -euo pipefail

sudo apt-get update -y
sudo apt-get install -y unzip jq curl

# AWS CLI v2
if ! command -v aws >/dev/null 2>&1; then
  cd /tmp
  curl -sSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o awscliv2.zip
  unzip -q awscliv2.zip
  sudo ./aws/install
  rm -rf aws awscliv2.zip
fi
aws --version

# Stratus Red Team (official release binary from DataDog)
SRT_VER="2.39.0"
if ! command -v stratus >/dev/null 2>&1; then
  cd /tmp
  curl -sSL "https://github.com/DataDog/stratus-red-team/releases/download/v${SRT_VER}/stratus-red-team_Linux_x86_64.tar.gz" -o stratus.tar.gz
  tar xzf stratus.tar.gz stratus
  sudo install -m 0755 stratus /usr/local/bin/stratus
  rm -f stratus.tar.gz stratus
fi
stratus version || true
echo "tooling ready"
