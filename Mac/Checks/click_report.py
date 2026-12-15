"""Verify the timed rounds before comparing valid hits per minute."""
import json
import statistics
import sys

for name in sys.argv[1:]:
    with open(name) as stream:
        d = json.load(stream)
    times = d.pop("times_ms")
    print(name, d)
    if not (d["complete"] and d["misses"] == 0 and 0 < len(times) == d["hits"] and
            min(times) > 0 and sum(times) <= 60000 and round(statistics.mean(times)) == d["average_ms"]):
        sys.exit("Incomplete or inaccurate round")
    print("median %.2f ms, p95 %.2f ms, first %.2f ms" %
          (statistics.median(times), sorted(times)[int(0.95 * (len(times)-1))], times[0]))
