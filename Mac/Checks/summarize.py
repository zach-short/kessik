"""Check every expected result before summarizing the seven warm repetitions."""
import csv
import statistics
import sys

for path in sys.argv[1:]:
    with open(path, newline="") as source:
        rows = list(csv.DictReader(source))
    expected = [(r, f, q) for r in range(8) for f in range(2) for q in range(3)]
    if [(int(a["round"]), int(a["frame"]), int(a["query"])) for a in rows] != expected:
        sys.exit(f"{path}: missing or unexpected timing")
    elapsed = [int(a["microseconds"]) / 1000 for a in rows]
    failed = sum(row["correct"] != "true" for row in rows)
    print(f"{path}: {failed} failures in 48, first warmup {elapsed[0]:.2f} ms")
    warm = elapsed[6:]
    totals = [sum(warm[i:i+6]) for i in range(0, len(warm), 6)]
    for name, sample in [("six queries", totals), ("new image", warm[::3]),
                         ("follow-up", [x for i,x in enumerate(warm) if i % 3])]:
        print(f"{name}: median {statistics.median(sample):.3f} ms, range {min(sample):.3f} to {max(sample):.3f}")
    if failed:
        sys.exit("Rejected")
