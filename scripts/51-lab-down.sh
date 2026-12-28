#!/usr/bin/env bash
# Spin the AWS detection lab DOWN. Default keeps config so spin-up is fast and
# costs stay at zero. Pass --full to delete the trail and log bucket entirely.
set -euo pipefail
ACCT="${ACCT:?set ACCT to your lab account id}"; REGION="${AWS_REGION:-us-east-2}"; TRAIL="${TRAIL:-ss-aws-lab-trail}"
BUCKET=ss-aws-lab-cloudtrail-$ACCT; PROX3="${PROX3:?set PROX3 to your hypervisor host}"; OPSVM="${OPSVM:?set OPSVM to the ops VM id}"
[ "$(aws sts get-caller-identity --query Account --output text)" = "$ACCT" ] || { echo "wrong AWS account, abort"; exit 1; }

aws cloudtrail stop-logging --name "$TRAIL" --region "$REGION" && echo "CloudTrail logging stopped"
ssh -o ConnectTimeout=8 root@$PROX3 "qm stop $OPSVM" 2>/dev/null && echo "aws-ops VM stopped" || echo "aws-ops already stopped"

if [ "${1:-}" = "--full" ]; then
  aws s3 rm "s3://$BUCKET" --recursive >/dev/null 2>&1 || true
  aws cloudtrail delete-trail --name "$TRAIL" --region "$REGION" || true
  aws s3api delete-bucket --bucket "$BUCKET" --region "$REGION" || true
  echo "FULL teardown done, trail and bucket deleted"
else
  echo "lab down, config kept (S3 bucket stays, pennies). Bring it back with 52-lab-up.sh"
fi
