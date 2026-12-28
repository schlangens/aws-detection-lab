---
title: The only witness in the cloud
subtitle: How AWS audit telemetry exposed a blind spot in my own detection and response pipeline
status: DRAFT - hold for approval before publishing to scottslab.io
tags: [aws, cloudtrail, wazuh, detection-engineering, soar, lab]
---

# The only witness in the cloud

![demo](demo.gif)

My detection fired, and then my own automation closed it as benign one second later.
That was not the result I built the lab to get, and it turned out to be the most
useful thing I found. The rule was right. The response was wrong. The gap between
them was a single telemetry field, and chasing that gap taught me more than the
attack did.

This is a home lab against a free-tier AWS account, labelled as lab throughout.

## Mechanism

In a cloud account there is no disk to image and no memory to grab. The attacker
never touches a machine I can seize, they make API calls with a credential. So the
record of a compromise lives mostly in one place, CloudTrail, the service that logs
API activity for the account. How much it logs depends on the service, the event
category, and how the trail is configured, management events by default and data
events only if you turn them on and pay for them. For this account the management
events alone carried the story.

That design is also where the weakness sits. Identity is the center of gravity. An
API call made with a stolen key is authenticated as the real owner, so the obvious
signals look the same. What can still differ is context, where the call came from,
what it did, whether it succeeded, and whether it fits that identity's normal
pattern. Detection in the cloud is largely the work of reading that context off the
audit log.

## Exposure

The behaviors I tested are legitimate API calls used by the wrong hands, which is
why they hide in plain sight.

A privilege grab is a short chain, a new user created, an administrator policy
attached, an access key minted, often within the same recorded second. Automated
provisioning can produce similar events, so the shape is a lead, not a verdict.
Going dark is a call that stops or deletes a CloudTrail trail, a defense-evasion
move, though not every intrusion bothers with it. Reconnaissance shows up as denied
calls, a credential testing what it can reach, where one denial is weak and a burst
is interesting. None of these need an exotic exploit, which is the point.

## Investigation

I generated these with Stratus Red Team, Datadog's open-source technique tool,
against the lab account only, then read the account back from CloudTrail.

The log held most of the story. Each event carried a time, the identity, a source
field, and the exact call. I could reconstruct a timeline, CreateUser, then
AttachUserPolicy with the AdministratorAccess policy, then CreateAccessKey, all from
one existing user within the same recorded second, then a denied AssumeRole, then a
StopLogging caught by a second trail still running. One caution I had to keep honest
with myself, those first three share a timestamp to the second, so the log shows
they happened close together, not their exact order.

Then the part I did not expect. The AttachUserPolicy detection fired at high severity
and my SOAR closed it as benign about a second later. The cause was a field.
CloudTrail records the caller address in a field named sourceIPAddress, and my
response logic keyed on a field named srcip. The address never reached the logic, so
it scored the alert as if it came from nowhere and auto-closed it. A detection that
works feeding a response that fails is a worse place to be than a missed detection,
because it looks handled.

## Defense

The immediate fix was small. As the shipper flattens each event it now copies
sourceIPAddress into the srcip field the pipeline reads, and the rest of the
pipeline promotes it from there. One honest wrinkle, sourceIPAddress is not always
an IP. For AWS service-initiated calls it can hold a service name, so the mapping
has to tolerate a value that is not an address and keep the original field intact
rather than overwrite it. That is a small data contract, not a one-line copy.

The harder problem is the one the failure exposed, and I do not think my first
answer was good enough. Once the real address flowed, my SOAR closed the alert
again, this time because the address sits in a network range it trusts. I first
called that correct. It is more accurate to say it behaved as configured. An IP
allowlist silently overriding a high-severity identity alert is a policy choice with
real residual risk, a trusted workstation can be compromised, an authorized admin
can act without authorization, a credential can be misused from inside a trusted
range, and several people can share one egress address. A stronger model weighs
identity, action severity, whether the change was authorized, and related activity,
rather than letting source address alone decide. And missing telemetry should have
an explicit stance, hold or escalate, not a silent drop in score. I fixed the field.
I also found a second problem in my own response design, and naming it is the more
useful result.

On architecture, Wazuh already ships a native aws-s3 integration that can pull
CloudTrail from S3, so the custom shipper was a choice, not a necessity. I built it
for direct control over normalization, the srcip mapping above is exactly the kind
of thing it let me own, and to understand the pipeline end to end. The trade is that
I now own its reliability and have to monitor its health, where the native module
would be less to maintain. Both are legitimate, and the point is knowing the
trade-off.

## Reflection

The audit log is the witness in the cloud and often the only one, but it tells the
part of the story the configured telemetry can see, no more. The work that made the
detections real was unglamorous, mapping fields into the shape the rest of the
pipeline expects, and attacking my own controls to watch them fire. A rule I have
never seen trigger is a guess.

What the experiment did not prove is as worth stating as what it did. It did not
show a key was exfiltrated, only that one was created. It did not establish the exact
order of same-second events. It ran in a single account from a trusted source, so it
did not exercise how the response behaves against a genuinely unknown origin, and it
did not test false positives during real administrative work. In production I would
add behavioral correlation across the privilege chain rather than alert on single
events, protect and monitor the collection pipeline as its own control, and replace
the source-address shortcut with context-aware triage. The detection was the easy
part. The investigation into why a working detection still failed is the part I would
keep.

The lab, the rules, the sanitized evidence and the CloudTrail-only timeline are in
the repo. It is built to be rebuilt.
