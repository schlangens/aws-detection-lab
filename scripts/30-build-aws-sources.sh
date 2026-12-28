#!/usr/bin/env bash
# Build the AWS detection sources for the ss-aws-lab lab account.
# CloudTrail (multi-region, validated) to a locked S3 bucket, plus GuardDuty.
# Guard is fail-closed, it refuses to run against any account but the lab.
set -euo pipefail

REGION="${AWS_REGION:-us-east-2}"
ACCT="${ACCT:?set ACCT to your own 12-digit lab account id, e.g. export ACCT=111111111111}"
BUCKET=ss-aws-lab-cloudtrail-${ACCT}
TRAIL=ss-aws-lab-trail
export AWS_DEFAULT_REGION=$REGION

# GUARD, fail-closed, verify identity is the lab account before any write
CALLER=$(aws sts get-caller-identity --query Account --output text)
if [ "$CALLER" != "$ACCT" ]; then
  echo "ABORT, authenticated to $CALLER not the lab account $ACCT"
  exit 1
fi
echo "guard ok, acting on lab account $ACCT in $REGION"

# 1. S3 log bucket, created locked down
if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
    --create-bucket-configuration LocationConstraint=$REGION >/dev/null
  echo "created bucket $BUCKET"
fi
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

cat > /tmp/ct-policy.json <<POL
{ "Version":"2012-10-17","Statement":[
 {"Sid":"AWSCloudTrailAclCheck","Effect":"Allow","Principal":{"Service":"cloudtrail.amazonaws.com"},"Action":"s3:GetBucketAcl","Resource":"arn:aws:s3:::${BUCKET}","Condition":{"StringEquals":{"aws:SourceArn":"arn:aws:cloudtrail:${REGION}:${ACCT}:trail/${TRAIL}"}}},
 {"Sid":"AWSCloudTrailWrite","Effect":"Allow","Principal":{"Service":"cloudtrail.amazonaws.com"},"Action":"s3:PutObject","Resource":"arn:aws:s3:::${BUCKET}/AWSLogs/${ACCT}/*","Condition":{"StringEquals":{"s3:x-amz-acl":"bucket-owner-full-control","aws:SourceArn":"arn:aws:cloudtrail:${REGION}:${ACCT}:trail/${TRAIL}"}}}
]}
POL
aws s3api put-bucket-policy --bucket "$BUCKET" --policy file:///tmp/ct-policy.json
echo "bucket locked, public access blocked, SSE on, CloudTrail write policy set"

# 2. CloudTrail trail
if ! aws cloudtrail get-trail-status --name "$TRAIL" 2>/dev/null >/dev/null; then
  aws cloudtrail create-trail --name "$TRAIL" --s3-bucket-name "$BUCKET" \
    --is-multi-region-trail --enable-log-file-validation >/dev/null
  echo "created trail $TRAIL"
fi
aws cloudtrail start-logging --name "$TRAIL"
echo "trail logging on"

# 3. GuardDuty detector, optional. The AWS Free Plan blocks GuardDuty with
# SubscriptionRequiredException, so this is best-effort and never fails the run.
# CloudTrail is the primary detection source, GuardDuty needs a Paid Plan upgrade.
DET=$(aws guardduty list-detectors --query 'DetectorIds[0]' --output text 2>/dev/null || echo None)
if [ "$DET" = "None" ] || [ -z "$DET" ]; then
  if DET=$(aws guardduty create-detector --enable --query DetectorId --output text 2>/dev/null); then
    echo "created GuardDuty detector $DET"
  else
    DET="skipped (Free Plan, needs Paid Plan upgrade)"
    echo "GuardDuty $DET"
  fi
else
  echo "GuardDuty detector exists $DET"
fi

echo "DONE bucket=$BUCKET trail=$TRAIL guardduty=$DET"
rm -f /tmp/ct-policy.json