"""AC-6.0-00 offline, wall-clock scheduler check. No SSH or remote nodes."""
import json
import random
import tempfile
import threading
import time
import uuid
from pathlib import Path

from test_monitor import monitor, ok


def main():
    nodes = [{"name": f"sim-{i}", "node_id": str(uuid.uuid4()), "enabled": True} for i in range(10)]
    healthy = [node["name"] for node in nodes[1:]]
    started = time.monotonic()
    samples = {node["name"]: [] for node in nodes}
    stop = threading.Event()

    def fetch(node, **kwargs):
        if node == nodes[0]:
            # Occupy one worker beyond the entire second sampling window.
            time.sleep(36)
            return {"state": "TIMEOUT"}
        return ok(at=time.time(), node_id=node["node_id"])

    def capture(node, record, received_at):
        samples[node["name"]].append((time.monotonic() - started, record["observation_state"]))
        if all(len(samples[name]) >= 3 for name in healthy):
            stop.set()

    with tempfile.TemporaryDirectory() as folder:
        engine = monitor.Monitor(nodes, monitor.Store(Path(folder) / "cache.db"), fetch,
                                 interval=30, timeout=40, concurrency=8, on_record=capture,
                                 rng=random.Random(60))
        limit = threading.Timer(75, stop.set)
        limit.start()
        try:
            stats = engine.run(stop=stop)
        finally:
            limit.cancel()
    slow = samples["sim-0"]
    intervals = [round(b[0] - a[0], 3) for name in healthy
                 for a, b in zip(samples[name], samples[name][1:])]
    passed = (stats["sampled_nodes"] == 10 and not stats["cache_write_errors"]
              and not stats["finding_write_errors"] and len(slow) == 1 and slow[0][1] == "TIMEOUT"
              and all(len(samples[n]) == 3 and samples[n][1][0] < slow[0][0]
                      and all(state == "OK" for _, state in samples[n]) for n in healthy)
              and all(26.5 <= interval <= 34 for interval in intervals))
    print(json.dumps({"passed": passed, **stats, "healthy_intervals_s": intervals,
                      "slow": slow, "sample_counts": {k: len(v) for k, v in samples.items()}}))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
