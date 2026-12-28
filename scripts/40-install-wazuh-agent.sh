#!/usr/bin/env bash
# Runs on aws-ops. Installs the Wazuh agent, points it at the lab manager over the
# tailnet, and tails the CloudTrail shipper output as JSON.
set -euo pipefail
WAZUH_MANAGER_IP="${WAZUH_MANAGER:-100.64.0.10}"  # set to your Wazuh manager
AGENT_NAME=aws-ops

if ! command -v wazuh-control >/dev/null 2>&1; then
  curl -fsSL https://packages.wazuh.com/key/GPG-KEY-WAZUH | sudo gpg --dearmor -o /usr/share/keyrings/wazuh.gpg
  echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" \
    | sudo tee /etc/apt/sources.list.d/wazuh.list >/dev/null
  sudo apt-get update -q
  sudo WAZUH_MANAGER="$WAZUH_MANAGER_IP" WAZUH_AGENT_NAME="$AGENT_NAME" apt-get install -y wazuh-agent
fi

# Add the CloudTrail localfile if not already present.
if ! sudo grep -q "/var/log/aws/cloudtrail.json" /var/ossec/etc/ossec.conf; then
  sudo sed -i 's#</ossec_config>#  <localfile>\n    <log_format>json</log_format>\n    <location>/var/log/aws/cloudtrail.json</location>\n  </localfile>\n</ossec_config>#' /var/ossec/etc/ossec.conf
fi

sudo systemctl daemon-reload
sudo systemctl enable --now wazuh-agent
sudo systemctl restart wazuh-agent
sleep 5
sudo grep -E "Connected to the server|Requesting a key|Valid key" /var/ossec/logs/ossec.log | tail -3
echo "agent status: $(sudo systemctl is-active wazuh-agent)"