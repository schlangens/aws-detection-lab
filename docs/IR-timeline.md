# Reading an identity compromise from CloudTrail alone

This is the kind of timeline I could hand to a client after a key compromise,
reconstructed only from CloudTrail. It is built from the lab detonations, with the
account id, ARNs and the source IP replaced with placeholders. It is a lab
exercise, not a real incident.

## Summary

An IAM principal was used to create a new administrative identity, mint a long-
lived access key for it, and attempt to disable audit logging. A separate burst of
denied calls shows the same window of probing. Every step below comes from a
CloudTrail management event, so each line has a time, an identity, a source IP and
the exact API call.

## Timeline (UTC)

| Time | Identity | Source IP | API call | Reading |
|---|---|---|---|---|
| 17:36:55 | user/ss-aws-lab-admin | 198.51.100.20 | CreateUser (malicious-iam-user) | A new identity appears, created by an existing user, not a human admin workflow. |
| 17:36:55 | user/ss-aws-lab-admin | 198.51.100.20 | AttachUserPolicy AdministratorAccess | The new identity is handed full admin in the same second. This is the escalation. |
| 17:36:55 | user/ss-aws-lab-admin | 198.51.100.20 | CreateAccessKey (malicious-iam-user) | A long-lived key is minted for the new identity, the thing an attacker carries off. |
| 17:55:xx | user/ss-aws-lab-admin | 198.51.100.20 | AssumeRole denied | A role the caller cannot assume is probed and returns AccessDenied, reconnaissance. |
| 17:56:17 | user/ss-aws-lab-admin | 198.51.100.20 | StopLogging | An attempt to turn off a trail, the move to go dark. Caught because another trail was still running. |

## What the log gives you, and what it does not

CloudTrail gives the who, the when, the from-where and the exact call, for both
successes and failures. That is enough to scope an identity compromise, name the
blast radius, and see the attacker trying to blind you.

What it does not give you is what happened inside any resource the attacker then
touched, and it does not give you the data events unless you pay to turn them on.
For this account the management events alone told the whole escalation story, which
is the point. The cheapest tier of logging, read properly, catches the moves that
matter most.

## The one gotcha that would have hidden all of this

Every line above carries a source IP. In the first run they did not, because the
field CloudTrail uses for the caller IP is not the field the pipeline keyed on, so
the response layer saw a blank IP and auto-closed the alerts. An IR timeline with a
blank source IP column is close to useless. Getting that one field mapped correctly
was the difference between this timeline existing and not.
