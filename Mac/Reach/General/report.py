"""Summarize scenario runs as a markdown table. Usage: python3 report.py run1.jsonl [run2.jsonl ...]"""

import json
import statistics
import sys
from collections import OrderedDict


def fmt(values):
    values = [v for v in values if v is not None]
    if not values:
        return "-"
    if len(values) == 1:
        return f"{values[0] / 1000:.1f}"
    return "/".join(f"{v / 1000:.1f}" for v in values)


def main():
    groups = OrderedDict()
    for path in sys.argv[1:]:
        tag = path.rsplit("/", 1)[-1].replace(".jsonl", "")
        for line in open(path):
            r = json.loads(line)
            groups.setdefault((r["id"], tag), []).append(r)
    print("| Scenario | Label | Run | Pass | Wrong actions | Unsupported claims | Local ack ms | Model feedback s | First correct action s | Verified result s |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    for (sid, tag), rows in groups.items():
        print(f"| {sid} {rows[0]['name']} | {rows[0]['label']} | {tag} | {sum(r['pass'] for r in rows)}/{len(rows)} | "
              f"{sum(r['wrong_actions'] for r in rows)} | {sum(r['unsupported_claims'] for r in rows)} | "
              f"{statistics.median(r['first_feedback_ms'] or 0 for r in rows):.0f} | "
              f"{fmt([r['first_model_feedback_ms'] for r in rows])} | {fmt([r['first_correct_action_ms'] for r in rows])} | "
              f"{fmt([r['verified_result_ms'] for r in rows])} |")


if __name__ == "__main__":
    main()
