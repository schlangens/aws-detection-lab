#!/usr/bin/env bash
# Runs on aws-ops. Creates the shipper dirs owned by the run user, installs a
# systemd service + 2-minute timer, and does a first shipping run.
set -euo pipefail
CT_BUCKET="${CT_BUCKET:-ss-aws-lab-cloudtrail-${ACCT:?set ACCT or CT_BUCKET}}"
CT_REGION=us-east-2
SH=/home/scott/aws-detection-lab/20-cloudtrail-shipper.sh

sudo mkdir -p /var/log/aws /var/lib/aws-ct-shipper
sudo chown scott:scott /var/log/aws /var/lib/aws-ct-shipper

sudo tee /etc/systemd/system/aws-ct-shipper.service >/dev/null <<UNIT
[Unit]
Description=Ship CloudTrail S3 logs to the Wazuh tail file
After=network-online.target
[Service]
Type=oneshot
User=scott
Environment=CT_BUCKET=${CT_BUCKET}
Environment=CT_REGION=${CT_REGION}
ExecStart=${SH}
UNIT

sudo tee /etc/systemd/system/aws-ct-shipper.timer >/dev/null <<UNIT
[Unit]
Description=Run the CloudTrail shipper every 2 minutes
[Timer]
OnBootSec=60
OnUnitActiveSec=120
[Install]
WantedBy=timers.target
UNIT

sudo systemctl daemon-reload
sudo systemctl enable --now aws-ct-shipper.timer
# first run now, inline env
CT_BUCKET=${CT_BUCKET} CT_REGION=${CT_REGION} bash "${SH}"
echo "lines in tail file: $(wc -l < /var/log/aws/cloudtrail.json)"