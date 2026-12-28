# AWS CloudTrail attack-and-detection lab

A self-contained cloud detection lab. It stands up a free-tier AWS account with
CloudTrail logging to a locked S3 bucket, ships those logs into Wazuh through a
small polling shipper, detonates real AWS attack techniques with Stratus Red Team,
and shows each one firing a mapped alert from CloudTrail alone.

Everything here runs in an isolated lab account and a throwaway lab VM. The attack
techniques are for that account only.

**Interactive demo** — open [`docs/demo.html`](docs/demo.html) to run each technique and
watch its detection, or [`docs/demo-terminal.html`](docs/demo-terminal.html) for the
terminal replay. Quick look below.

![demo](docs/demo.gif)

## What it detects

| Attack | Technique | Alert |
|---|---|---|
| Attach AdministratorAccess to an IAM user | T1098.003 Account Manipulation | AWS privilege escalation, level 12 |
| Create a new IAM user | T1136.003 Create Account | AWS IAM user created |
| Create an access key | T1098.001 Additional Cloud Credentials | AWS IAM access key created |
| Stop CloudTrail logging | T1562.008 Disable Cloud Logs | AWS CloudTrail logging stopped, level 12 |
| Call denied by IAM (AssumeRole) | T1078 Valid Accounts | AWS API call denied |

The point is that all of it comes from one source, the CloudTrail management-event
log, with no agent on the attacker and no network capture.

## Architecture

```
  AWS account
  ├── CloudTrail (multi-region) ──► S3 (encrypted, public access blocked)
                                      │
  lab ops VM                          │ shipper polls every 2 min
  ├── pull new objects, gunzip, flatten Records[] ──► /var/log/aws/cloudtrail.json
  └── Wazuh agent ───────────────────────────────────► Wazuh manager
                                                         └── custom rules 160200-160205
```

The shipper copies the CloudTrail source IP into a top-level `srcip` as it
flattens each event, so the SIEM and SOAR score the real caller IP. See the
walkthrough for why that one field matters.

## Quick start

Set your own account, bucket and manager first. The scripts fail closed if the
account does not match the one you pin in the build script.

```bash
# 1. on the lab ops VM, install the tooling
bash scripts/10-install-aws-tooling.sh

# 2. build the AWS sources (CloudTrail -> locked S3). Pin YOUR account id first.
bash scripts/30-build-aws-sources.sh

# 3. ship CloudTrail into Wazuh
export CT_BUCKET=<your-trail-bucket> CT_REGION=<your-region>
bash scripts/25-setup-shipper.sh

# 4. enroll the Wazuh agent
export WAZUH_MANAGER=<your-manager-ip>
bash scripts/40-install-wazuh-agent.sh

# 5. on the Wazuh manager, append the rules and restart
#    detections/wazuh/aws-cloudtrail-rules.xml -> /var/ossec/etc/rules/local_rules.xml

# 6. generate the validation events, then watch the alerts fire
#    I validate with Stratus Red Team (see Credits) against the lab account only.
#    This repo is about the detections, not a how-to for the attacks, so the
#    technique catalogue lives in Stratus's own docs, not here.
```

## Spin up and down

The lab costs effectively nothing on the free plan, but the ops VM and logging can
be parked between demos.

```bash
bash scripts/51-lab-down.sh          # stop logging and the ops VM, keep config
bash scripts/51-lab-down.sh --full   # also delete the trail and bucket
bash scripts/52-lab-up.sh            # start the ops VM and resume logging
```

## Layout

- `scripts/` install tooling, build the AWS sources, run and manage the shipper, enroll the agent, spin the lab up and down, render the demo.
- `detections/wazuh/` the six CloudTrail detection rules, 160200-160205.
- `evidence/` sample alerts captured from real detonations, scrubbed.
- `docs/` the walkthrough, the CloudTrail-only IR timeline, and the demo.

## Credits and tools

This lab stands on other people's tools. Credit where it is due.

- [Stratus Red Team](https://stratus-red-team.cloud) by Datadog, the attack-technique
  detonator ([github.com/DataDog/stratus-red-team](https://github.com/DataDog/stratus-red-team), Apache-2.0).
- [Wazuh](https://wazuh.com) the open-source SIEM that runs the detection rules.
- [asciinema](https://asciinema.org) for the terminal replay.
- [MITRE ATT&CK](https://attack.mitre.org/matrices/enterprise/cloud/) cloud matrix for the technique mappings.
- AWS CloudTrail is the single detection source.

## Safety

Lab only. Stratus Red Team detonates real techniques against the lab account and
reverts each one. Never point it at an account you do not own. The account id,
ARNs and source IPs in this repo are doc-range placeholders.
