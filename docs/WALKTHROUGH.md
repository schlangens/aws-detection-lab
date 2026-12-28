# Catching AWS attacks from CloudTrail alone, with Wazuh

I wanted to see cloud attacks the way a defender sees them, from the audit log and
nothing else. No endpoint agent on the attacker, no network capture, just the
record AWS keeps of the API activity the trail is configured to capture. So I built a small lab that detonates real
AWS attack techniques and catches each one in Wazuh using CloudTrail as the only
source.

Everything below runs against an isolated free-tier AWS account and a small lab
VM. Nothing here is production and it is always labelled as lab.

![demo](demo.gif)

## The setup

One AWS account with a multi-region CloudTrail trail writing to an S3 bucket that
is encrypted and blocked from public access. One small Ubuntu VM in my home lab
does the shipping, and it reports to the same Wazuh manager the rest of my lab
uses.

The piece worth explaining is the shipper, and it was a choice. Wazuh already ships
a native aws-s3 integration that can pull CloudTrail from S3, so I did not have to
build my own. I built it anyway, for direct control over normalization and to
understand the pipeline end to end, accepting that I then own its reliability where
the native module would be less to maintain. The shipper polls the trail bucket,
downloads and unzips each new object, flattens the Records array to one JSON line
per event, and appends to a file the Wazuh agent tails, on a timer.

```
  AWS account
  ├── CloudTrail (multi-region) -> S3 (encrypted, no public access)
                                     │
  home-lab ops VM                    │ poll every 2 min
  ├── shipper: pull, gunzip, flatten -> /var/log/aws/cloudtrail.json
  └── Wazuh agent  ──────────────────────> Wazuh manager -> rules 160200-160205
```

Because the flattened events are JSON, Wazuh parses their fields automatically, so
the rules match on real CloudTrail fields like eventName, eventSource and the
policy ARN in the request.

## The one that bit me, the missing source IP

The first detonation fired the right alert and then my SOAR immediately closed it
as benign. The reason is a good lesson. My SOAR scores an alert by its source IP,
read from a field called srcip. CloudTrail does record the caller IP, but it names
the field sourceIPAddress, so srcip arrived empty and the SOAR read it as 0.0.0.0
and auto-closed on a zero score.

The fix is small, but not one line. The shipper copies sourceIPAddress into a
top-level srcip as it flattens each event. The catch is that sourceIPAddress is not
always an address. For AWS service-initiated calls it can hold a service name, so
the mapping has to tolerate a non-IP value and preserve the original field rather
than overwrite it. That is a small data contract, keep the raw value, normalize a
copy, and decide what a missing or non-IP value means downstream.

There is a second layer, and I do not think my first answer was good enough. With
the real address flowing, the SOAR closed the alert again, this time because the
address sits in a network range it trusts. I first called that correct. It is more
honest to say it behaved as configured. An IP allowlist that silently overrides a
high-severity identity alert carries real residual risk, a trusted workstation can
be compromised, an authorized admin can act without authorization, a credential can
be misused from inside a trusted range, and several people can share one egress
address. Source address alone should not decide a high-severity identity alert, and
missing telemetry should have an explicit stance, hold or escalate, not a silent
drop in score. I fixed the field and then found a second problem in my own response
design.

The general rule, for any log source you pull into a SIEM, is that the field names
the source uses are rarely the field names your detection and response logic
expects, and the mapping is part of the detection, not an afterthought.

## Attack 1, IAM privilege escalation

A classic persistence and escalation move, create a new IAM user, attach the
AdministratorAccess managed policy to it, and mint an access key for it. Detonated
with Stratus Red Team.

This fires three ways from one technique. CreateUser is the new identity,
AttachUserPolicy with the AdministratorAccess ARN is the escalation, and
CreateAccessKey is the new credential the attacker would walk away with. The
escalation rule is the high-severity one, level 12, mapped to T1098.003.

## Attack 2, CloudTrail tampering

Turning off logging is often an early move once an attacker is inside, so they can
work in the dark. Stratus stands up a trail and stops it, which is the StopLogging
API call. My trail is multi-region, so it records the StopLogging call against the
other trail even as it happens.

That is the point of the rule, level 12, mapped to T1562.008. You detect the
attempt to go dark from the log that is still running, before the attacker
finishes.

## Attack 3, denied reconnaissance

Not every attack succeeds, and the failures are signal. An attempt to assume a
role the caller is not allowed to assume returns AccessDenied, and CloudTrail
records the failed attempt with the identity that made it.

A burst of AccessDenied events is one of the clearest early signs of an attacker
or a compromised key probing what it can reach. The rule catches the errorCode,
mapped to T1078.

## What fired

| Attack | Technique | Alert |
|---|---|---|
| Attach AdministratorAccess to a user | T1098.003 | AWS privilege escalation, level 12 |
| Create a new IAM user | T1136.003 | AWS IAM user created |
| Create an access key | T1098.001 | AWS IAM access key created |
| Stop CloudTrail logging | T1562.008 | AWS CloudTrail logging stopped, level 12 |
| Assume-role denied | T1078 | AWS API call denied |

## What I took from it

The audit log is enough to catch a lot, if you treat it as a first-class source
and not a compliance checkbox. CloudTrail recorded the escalation, the attempt to
disable logging, and the denied probe, all with the identity behind each one, and
all without anything running on the attacker side.

The field-mapping lesson is the one I will carry forward. A detection is only as
good as the fields it can read. A blank source IP did not just lose a column, it
made the response layer close every cloud alert blindly. Getting that one field
mapped turned the SOAR from closing everything on a zero IP into triaging on the
real one.

The scripts, the Wazuh rules and the sample alerts are in the repo. It is a lab,
built to be rebuilt.
