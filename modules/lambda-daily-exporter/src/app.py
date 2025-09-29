import os, json, time, datetime, math, gzip, io
import boto3

REGION = os.environ.get("AWS_REGION", "us-east-1")
BUCKET = os.environ["BUCKET"]
LOG_GROUPS = json.loads(os.environ.get("LOG_GROUPS_JSON", "[]"))
METRIC_QUERIES = json.loads(os.environ.get("METRIC_QUERIES_JSON", "[]"))
XRAY_LOOKBACK_HOURS = int(os.environ.get("XRAY_LOOKBACK_HOURS", "24"))

logs = boto3.client("logs", region_name=REGION)
s3   = boto3.client("s3", region_name=REGION)
cw   = boto3.client("cloudwatch", region_name=REGION)
xray = boto3.client("xray", region_name=REGION)

def _utc_day_range_yesterday():
    # Yesterday 00:00:00Z .. Today 00:00:00Z
    today = datetime.datetime.utcnow().replace(hour=0, minute=0, second=0, microsecond=0)
    yday = today - datetime.timedelta(days=1)
    # exportTask takes ms epoch
    return int(yday.timestamp()*1000), int(today.timestamp()*1000), yday.strftime("%Y-%m-%d")

def _put_json(bucket, key, obj):
    body = (json.dumps(obj, separators=(",", ":"), default=str)).encode("utf-8")
    s3.put_object(Bucket=bucket, Key=key, Body=body, ContentType="application/json")

def export_logs():
    start_ms, end_ms, ydate = _utc_day_range_yesterday()
    prefix = f"logs/{ydate}/"
    for lg in LOG_GROUPS:
        task_name = f"export-{lg.strip('/').replace('/','_')}-{ydate}"
        try:
            logs.create_export_task(
                taskName=task_name,
                logGroupName=lg,
                fromTime=start_ms,
                to=end_ms,
                destination=BUCKET,
                destinationPrefix=prefix + lg.strip("/").replace("/", "_")
            )
        except logs.exceptions.LimitExceededException:
            # too many concurrent exports; skip/try next run
            print(f"CreateExportTask throttled for {lg}; will retry next run")
        except logs.exceptions.ClientError as e:
            # nonexistent groups or perms issues
            print(f"CreateExportTask failed for {lg}: {e}")

def export_metrics():
    start_ms, end_ms, ydate = _utc_day_range_yesterday()
    start = datetime.datetime.utcfromtimestamp(start_ms/1000)
    end   = datetime.datetime.utcfromtimestamp(end_ms/1000)

    if not METRIC_QUERIES:
        print("export_metrics: no METRIC_QUERIES configured; skipping")
        return

    metric_data_queries = []
    for q in METRIC_QUERIES:
        dims = [{"Name": k, "Value": v} for k, v in q.get("dimensions", {}).items()]
        metric_data_queries.append({
            "Id": q["id"],
            "MetricStat": {
                "Metric": {
                    "Namespace": q["namespace"],
                    "MetricName": q["metric_name"],
                    "Dimensions": dims
                },
                "Period": q["period"],
                "Stat": q["stat"]
            },
            "ReturnData": True
        })

    results = []
    next_token = None
    while True:
        kwargs = {
            "MetricDataQueries": metric_data_queries,
            "StartTime": start,
            "EndTime": end
        }
        if next_token:
            kwargs["NextToken"] = next_token

        resp = cw.get_metric_data(**kwargs)
        results.extend(resp.get("MetricDataResults", []))
        next_token = resp.get("NextToken")
        if not next_token:
            break

    key = f"metrics/{ydate}/metrics.json"
    _put_json(BUCKET, key, {"range": {"start": start.isoformat(), "end": end.isoformat()}, "results": results})
    print(f"export_metrics: wrote s3://{BUCKET}/{key}")

def export_traces():
    # last XRAY_LOOKBACK_HOURS ending at 00:00 UTC today
    today_utc = datetime.datetime.utcnow().replace(hour=0, minute=0, second=0, microsecond=0)
    start = today_utc - datetime.timedelta(hours=XRAY_LOOKBACK_HOURS)
    end   = today_utc
    ydate = (today_utc - datetime.timedelta(days=1)).strftime("%Y-%m-%d")

    summaries = []
    next_token = None
    while True:
        kwargs = {"StartTime": start, "EndTime": end, "Sampling": False}
        if next_token:
            kwargs["NextToken"] = next_token

        resp = xray.get_trace_summaries(**kwargs)
        summaries.extend(resp.get("TraceSummaries", []))
        next_token = resp.get("NextToken")
        if not next_token:
            break

    # Fetch full traces in batches of 5-10 to keep it light
    trace_ids = [s["Id"] for s in summaries]
    full_traces = []
    for i in range(0, len(trace_ids), 10):
        batch = trace_ids[i:i+10]
        if not batch:
            continue
        resp = xray.batch_get_traces(TraceIds=batch)
        full_traces.extend(resp.get("Traces", []))

    base = f"traces/{ydate}/"
    _put_json(BUCKET, base + "trace-summaries.json", {
        "range": {"start": start.isoformat(), "end": end.isoformat()},
        "summaries_count": len(summaries)
    })

    # Store full traces in a compressed ndjson file for size efficiency
    buf = io.BytesIO()
    with gzip.GzipFile(fileobj=buf, mode="wb") as gz:
        for t in full_traces:
            line = json.dumps(t, separators=(",", ":"), default=str) + "\n"
            gz.write(line.encode("utf-8"))
    s3.put_object(Bucket=BUCKET, Key=base + "traces.ndjson.gz", Body=buf.getvalue(), ContentType="application/gzip")
    print(f"export_traces: wrote s3://{BUCKET}/{base}trace-summaries.json and traces.ndjson.gz")

def lambda_handler(event, context):
    export_logs()
    export_metrics()
    export_traces()
    return {"ok": True}
