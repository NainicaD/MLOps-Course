"""Sends a steady stream of /predict requests to the load balancer and
prints, every few seconds, which model versions answered and how many
requests failed. Run it in a second terminal during a rollout to see
traffic move from v1 to v2 (or back) without errors.

Uses only the Python standard library.

Example:
  python3 tools/watch_versions.py --url http://LB_IP --duration 600
"""

import argparse
import csv
import json
import time
import urllib.error
import urllib.request
from collections import Counter
from datetime import datetime
from pathlib import Path

SAMPLES = Path(__file__).resolve().parent.parent / "load_test" / "sample_requests.json"


def send(url, payload, timeout):
    body = json.dumps({"features": payload}).encode()
    req = urllib.request.Request(
        url.rstrip("/") + "/predict",
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            data = json.loads(resp.read())
            return data.get("model_version", "unknown"), data.get("served_by", "")
    except urllib.error.HTTPError as err:
        return f"error_{err.code}", ""
    except Exception:
        return "error_conn", ""


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--url", required=True, help="e.g. http://34.120.1.2")
    parser.add_argument("--duration", type=int, default=600, help="seconds")
    parser.add_argument("--interval", type=float, default=0.25, help="seconds between requests")
    parser.add_argument("--report-every", type=int, default=10, help="seconds")
    parser.add_argument("--timeout", type=float, default=5.0)
    parser.add_argument("--out", default="results/watch_versions.csv")
    args = parser.parse_args()

    samples = json.loads(SAMPLES.read_text())
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)

    total = Counter()
    window = Counter()
    window_vms = set()
    start = time.time()
    last_report = start
    i = 0

    with out_path.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["timestamp", "result", "served_by"])
        print(f"Watching {args.url} for {args.duration}s (Ctrl+C to stop early)")
        try:
            while time.time() - start < args.duration:
                result, vm = send(args.url, samples[i % len(samples)], args.timeout)
                i += 1
                total[result] += 1
                window[result] += 1
                if vm:
                    window_vms.add(vm)
                writer.writerow([datetime.now().isoformat(timespec="seconds"), result, vm])

                if time.time() - last_report >= args.report_every:
                    stamp = datetime.now().strftime("%H:%M:%S")
                    parts = "  ".join(f"{k}={v}" for k, v in sorted(window.items()))
                    print(f"[{stamp}] {parts}  vms={len(window_vms)}")
                    window.clear()
                    window_vms.clear()
                    last_report = time.time()
                time.sleep(args.interval)
        except KeyboardInterrupt:
            pass

    errors = sum(v for k, v in total.items() if k.startswith("error"))
    print("\nTotals:", dict(sorted(total.items())))
    print(f"Requests: {sum(total.values())}  Errors: {errors}")
    print(f"Per-request log saved to {out_path}")


if __name__ == "__main__":
    main()
