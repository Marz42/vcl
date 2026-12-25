"""One fresh curl per observation. No SSH, credential parsing or Fleet mutations."""
import argparse
import concurrent.futures
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import threading
import time
from datetime import datetime, timezone
from urllib.parse import urlsplit

LANES = ("alice-a", "bob-a", "alice-b", "bob-b")


def target():
    url = os.environ.get("FIELD_URL", "")
    expected = os.environ.get("FIELD_SHA256", "").lower()
    try:
        parts = urlsplit(url)
        if (parts.scheme != "https" or not parts.hostname or parts.username is not None
                or parts.password is not None or parts.port == 0 or "?" in url or "#" in url
                or not re.fullmatch(r'[!-~]{1,2048}', url) or '"' in url or "\\" in url
                or not re.fullmatch("[a-f0-9]{64}", expected)):
            raise ValueError
    except ValueError:
        raise SystemExit("Set FIELD_URL to a plain HTTPS URL and FIELD_SHA256 to the known body digest.") from None
    return url, expected


def request(curl, env, url, expected, port, timeout):
    args = [curl, "-q", "--silent", "--proto", "=https", "--globoff", "--max-filesize", "65536",
            "--max-time", str(timeout), "--connect-timeout", str(timeout), "--write-out", "\n%{http_code}"]
    if port is None:
        args += ["--proxy", "", "--noproxy", "*"]
    else:
        args += ["--proxy", f"socks5h://127.0.0.1:{port}", "--noproxy", ""]
    try:
        result = subprocess.run([*args, "--config", "-"], input=f'url = "{url}"\n'.encode(),
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env, timeout=timeout + 1)
    except subprocess.TimeoutExpired:
        return "LOCAL_TIMEOUT", None, None
    body, _, code = result.stdout.rpartition(b"\n")
    http = int(code) if re.fullmatch(rb"[1-5]\d\d", code) else None
    if result.returncode:
        return "CURL_ERROR", result.returncode, http
    if http != 200:
        return "HTTP_ERROR", 0, http
    if hashlib.sha256(body).hexdigest() != expected:
        return "BODY_MISMATCH", 0, http
    return "OK", 0, http


def summary(rows):
    times = sorted(r["elapsed_ms"] for r in rows if r["state"] == "OK")
    # Only bracket a failure between two successes with no empty sampling slot.
    runs, previous, failed, incomplete = [], None, False, False
    for row in rows:
        if row["state"] == "GAP":
            previous, failed, incomplete = None, False, True
        elif row["state"] != "OK":
            failed = True
        else:
            if failed:
                if previous is None:
                    incomplete = True
                else:
                    runs.append(row["end_ms"] - previous["start_ms"])
            previous, failed = row, False
    gaps = sum(r["state"] == "GAP" for r in rows)
    return {"slots": len(rows), "attempts": len(rows) - gaps, "ok": len(times), "gaps": gaps,
            "timeouts": sum(r.get("curl_rc") == 28 or r["state"] == "LOCAL_TIMEOUT" for r in rows),
            "successful_p50_ms": statistics.median(times) if times else None,
            "successful_p95_ms": times[math.ceil(.95 * len(times)) - 1] if times else None,
            "bracketed_failure_ms": runs, "incomplete": incomplete or failed}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lane", action="append", default=[], help="e.g. alice-a=18081. Direct is always sampled.")
    parser.add_argument("--seconds", type=int, default=90)
    parser.add_argument("--interval", type=float, default=1.0)
    parser.add_argument("--timeout", type=float, default=5.0)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    if not (1 <= args.seconds <= 900 and .5 <= args.interval <= 10 and .5 <= args.timeout <= 15):
        parser.error("seconds 1..900, interval 0.5..10, timeout 0.5..15")
    ports = {"direct": None}
    for value in args.lane:
        label, _, raw = value.partition("=")
        if (label not in LANES or label in ports or not re.fullmatch("[0-9]{1,5}", raw)
                or not 1 <= int(raw) <= 65535 or int(raw) in ports.values()):
            parser.error("use unique local SOCKS ports and labels alice-a, bob-a, alice-b, bob-b")
        ports[label] = int(raw)
    url, expected = target()
    curl = shutil.which("curl")
    if not curl:
        parser.error("curl is required")
    env = {k: v for k, v in os.environ.items()
           if not k.lower().endswith("_proxy") and not k.upper().startswith("FIELD_")}
    start = time.monotonic()
    slots = math.ceil(args.seconds / args.interval)

    def collect(lane, port):
        for slot in range(slots):
            due = start + slot * args.interval
            time.sleep(max(0, due - time.monotonic()))
            began = time.monotonic()
            if began - due >= args.interval:
                yield {"lane": lane, "slot": slot, "scheduled_ms": round(1000 * slot * args.interval),
                       "state": "GAP"}
                continue
            utc = datetime.now(timezone.utc).isoformat(timespec="milliseconds")
            state, rc, http = request(curl, env, url, expected, port, args.timeout)
            ended = time.monotonic()
            yield {"lane": lane, "slot": slot, "utc": utc, "scheduled_ms": round(1000 * slot * args.interval),
                   "start_ms": round((began - start) * 1000), "end_ms": round((ended - start) * 1000),
                   "elapsed_ms": round((ended - began) * 1000), "state": state, "curl_rc": rc, "http": http}

    if args.out.exists():
        parser.error("output exists, preserve the original and choose another filename")
    with os.fdopen(os.open(args.out, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w", encoding="utf-8") as out:
        lock = threading.Lock()

        def write(lane, port):
            rows = []
            for row in collect(lane, port):
                with lock:
                    out.write(json.dumps(row) + "\n")
                    out.flush()
                rows.append(row)
            return summary(rows)

        with concurrent.futures.ThreadPoolExecutor(max_workers=len(ports)) as pool:
            futures = {lane: pool.submit(write, lane, port) for lane, port in ports.items()}
            print(json.dumps({lane: job.result() for lane, job in futures.items()}, indent=2))


if __name__ == "__main__":
    main()
