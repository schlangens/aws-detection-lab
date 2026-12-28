#!/usr/bin/env bash
# Spin the AWS detection lab UP for a demo.
set -euo pipefail
ACCT="${ACCT:?set ACCT to your lab account id}"; REGION="${AWS_REGION:-us-east-2}"; TRAIL="${TRAIL:-ss-aws-lab-trail}"
PROX3="${PROX3:?set PROX3 to your hypervisor host}"; OPSVM="${OPSVM:?set OPSVM to the ops VM id}"; OPS="${OPS:?set OPS to the ops VM address}"
[ "$(aws sts get-caller-identity --query Account --output text)" = "$ACCT" ] || { echo "wrong AWS account, abort"; exit 1; }

ssh -o ConnectTimeout=8 root@$PROX3 "qm start $OPSVM" 2>/dev/null && echo "aws-ops VM starting" || echo "aws-ops already running"
echo "waiting for aws-ops ssh..."
for i in $(seq 1 30); do
  ssh -i ~/.ssh/aws_ops_ed25519 -o ConnectTimeout=5 -o BatchMode=yes scott@$OPS 'true' 2>/dev/null && break || sleep 5
done
aws cloudtrail start-logging --name "$TRAIL" --region "$REGION" && echo "CloudTrail logging started"
echo "lab up. Shipper timer resumes on boot. Detonate with: ssh scott@$OPS 'stratus detonate <technique>'"
