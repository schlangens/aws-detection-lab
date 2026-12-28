#!/usr/bin/env bash
# Runs on the aws-ops VM on a systemd timer. Pulls new CloudTrail objects from the
# trail S3 bucket, flattens each Records[] entry to one JSON line, and appends to
# /var/log/aws/cloudtrail.json which a Wazuh localfile tails (log_format json).
#
# Env:
#   CT_BUCKET   trail S3 bucket name (required)
#   CT_PREFIX   key prefix, default AWSLogs
#   CT_REGION   region, default us-east-2
set -euo pipefail

: "${CT_BUCKET:?set CT_BUCKET to the trail S3 bucket}"
CT_PREFIX="${CT_PREFIX:-AWSLogs}"
CT_REGION="${CT_REGION:-us-east-2}"

OUT=/var/log/aws/cloudtrail.json
STATE=/var/lib/aws-ct-shipper/seen.txt
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
# Dirs are pre-created and owned by the run user by 25-setup-shipper.sh, no sudo here.
mkdir -p "$(dirname "$OUT")" "$(dirname "$STATE")"
touch "$OUT" "$STATE"

# List trail objects, ship any key not already in the state file.
aws s3api list-objects-v2 --bucket "$CT_BUCKET" --prefix "$CT_PREFIX" \
  --query 'Contents[].Key' --output text --region "$CT_REGION" 2>/dev/null | tr '\t' '\n' \
| while read -r key; do
    [ -z "$key" ] && continue
    grep -qxF "$key" "$STATE" 2>/dev/null && continue
    f="$WORK/$(basename "$key")"
    aws s3 cp "s3://$CT_BUCKET/$key" "$f" --region "$CT_REGION" >/dev/null 2>&1 || continue
    # CloudTrail objects are gzip JSON with a top-level Records array. Copy the
    # caller IP into a top-level srcip so Wazuh's json decoder promotes it to the
    # alert srcip field, otherwise the Shuffle SOAR sees 0.0.0.0 and auto-closes.
    gunzip -c "$f" 2>/dev/null | jq -c '.Records[]? | . + {srcip: .sourceIPAddress}' 2>/dev/null >> "$OUT" || true
    echo "$key" >> "$STATE"
  done
echo "shipped through $(date -u +%FT%TZ)"
