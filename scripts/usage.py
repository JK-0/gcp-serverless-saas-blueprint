#!/usr/bin/env python3
"""Show how much of Cloud Run's monthly free allowance a project has used.

Reads live metrics from Cloud Monitoring for every service in the project, since
the start of the billing month (US Pacific time). With --fail-at, ends with an
error at that percentage, so a scheduled GitHub workflow turns into an alert.
It never stops or changes anything.

The allowance belongs to the billing account, so other projects on it count too.
Pass each of them. Jobs have their own allowance and aren't included.
Needs the Google Cloud CLI, signed in with permission to read metrics.
"""
import argparse
import json
import subprocess
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

FREE = {
    "Requests": ("run.googleapis.com/request_count", 2_000_000),
    "vCPU-seconds": ("run.googleapis.com/container/cpu/allocation_time", 180_000),
    "GiB-seconds": ("run.googleapis.com/container/memory/allocation_time", 360_000),
}


def month_start(now):
    pacific = now.astimezone(ZoneInfo("America/Los_Angeles"))
    return pacific.replace(day=1, hour=0, minute=0, second=0, microsecond=0).astimezone(timezone.utc)


def access_token():
    return subprocess.run(["gcloud", "auth", "print-access-token"], check=True,
                          capture_output=True, text=True, timeout=60).stdout.strip()


def fetch(url, token):
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def metric_total(project, metric, start, end, token):
    seconds = max(60, int((end - start).total_seconds()))
    query = {
        "filter": f'metric.type="{metric}" AND resource.type="cloud_run_revision"',
        "interval.startTime": f"{start:%Y-%m-%dT%H:%M:%SZ}",
        "interval.endTime": f"{end:%Y-%m-%dT%H:%M:%SZ}",
        "aggregation.alignmentPeriod": f"{seconds}s",
        "aggregation.perSeriesAligner": "ALIGN_SUM",
        "aggregation.crossSeriesReducer": "REDUCE_SUM",
    }
    url = f"https://monitoring.googleapis.com/v3/projects/{project}/timeSeries?{urllib.parse.urlencode(query)}"
    total = 0.0
    for series in fetch(url, token).get("timeSeries", []):
        for point in series["points"]:
            value = point["value"]
            total += float(value.get("doubleValue", value.get("int64Value", 0)))
    return total


def report(projects, fail_at=None, now=None, token=None):
    """Print usage. Return True when it has reached fail_at percent."""
    now = now or datetime.now(timezone.utc)
    start, token = month_start(now), token or access_token()
    print(f"Cloud Run usage since {start:%Y-%m-%d %H:%M} UTC: {', '.join(projects)}")
    highest = 0.0
    for label, (metric, limit) in FREE.items():
        used = sum(metric_total(project, metric, start, now, token) for project in projects)
        percent = used / limit * 100
        highest = max(highest, percent)
        print(f"  {label:<13}{used:>12,.0f} of {limit:>9,}  {percent:>6.1f}%")
    return fail_at is not None and highest >= fail_at


def main():
    parser = argparse.ArgumentParser(description="Show Cloud Run usage against the monthly free allowance.")
    parser.add_argument("--projects", required=True, nargs="+", metavar="PROJECT_ID")
    parser.add_argument("--fail-at", type=float, metavar="PERCENT", help="end with an error at this percentage")
    args = parser.parse_args()
    if report(args.projects, args.fail_at):
        print(f"::error title=Free allowance::Usage has reached {args.fail_at:g}% of the monthly free allowance")
        sys.exit(1)


if __name__ == "__main__":
    main()
