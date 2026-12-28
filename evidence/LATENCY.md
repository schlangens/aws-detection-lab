# Detection delivery latency

Measured end to end, from the AWS API call (`eventTime` in the CloudTrail record) to
the Wazuh alert timestamp, for the five sanitized detections in
`aws-cloudtrail-alerts.jsonl`. Both timestamps are in the alert JSON, so the
calculation is reproducible from the evidence file.

| rule | event | eventTime (UTC) | alert time (UTC) | delta |
| ---- | ----- | --------------- | ---------------- | ----- |
| 160201 | AttachUserPolicy | 18:40:05 | 18:45:34 | 330 s |
| 160202 | CreateUser | 18:40:05 | 18:45:34 | 330 s |
| 160203 | CreateAccessKey | 18:40:05 | 18:45:36 | 332 s |
| 160204 | StopLogging | 17:56:17 | 18:01:26 | 310 s |
| 160205 | AssumeRole denied | 17:55:53 | 18:01:26 | 334 s |

n=5, min 310 s, max 334 s, median 330 s, so about 5.5 minutes.

Most of that is CloudTrail delivery to S3 (AWS documents management events as
typically delivered within about five minutes). The shipper polls S3 every 120 s and
the Wazuh agent forwards on the next cycle, which accounts for the rest. This is a
small sample from one account, not a measured distribution, and it does not include a
false-positive or legitimate-activity run.

Recompute:

    python3 - <<'PY'
    import json,datetime
    for l in open('evidence/aws-cloudtrail-alerts.jsonl'):
        o=json.loads(l); d=o['data']
        e=datetime.datetime.fromisoformat(d['eventTime'].replace('Z','+00:00'))
        a=datetime.datetime.fromisoformat(o['timestamp'])
        print(o['rule']['id'], round((a-e).total_seconds()),'s')
    PY
