"""Check the two saved versions and replay their decisions without new inference."""
import json
import os
from pathlib import Path
from statistics import median
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from check import records, summarize
from regression import require_offline
from replay import replay


def checked(prior, dest):
    runs = [records(dest / ("adapted" + suffix), prior / "suite/control") for suffix in ("", "-2")]
    assert (dest/"plan.safetensors").read_bytes() == (prior/"adapted/plan.safetensors").read_bytes()
    return runs


def comparison(prior, results):
    before, after = [checked(prior, results / key) for key in ("start", "binding")]
    assert all(a["plan"]["answer"] == b["plan"]["proposal"]
               for left, right in zip(before, after) for a, b in zip(left["tasks"], right["tasks"]))
    shared = [items for items in zip(*(r["tasks"] for r in before + after)) if all(t["passed"] for t in items)]
    times = [round(median(task["seconds"] for group in shared for task in group[k:k+2])*1000)
             for k in (0, 2)]
    return {"start": summarize(before), "binding": summarize(after), "shared_tasks": len(shared),
            "paired_ms": times, "total_raw_correct": sum(t["passed"] for r in before for t in r["tasks"])}


if __name__ == "__main__":
    require_offline()
    prior, results = map(lambda s: Path(s).resolve(), sys.argv[1:3])
    print(json.dumps(comparison(prior, results)), flush=True)
    os.environ["REACH_WORDS"] = str(prior / "words")
    for key in ("start", "binding"):
        for saved in checked(prior, results / key):
            replay(Path.home()/"Services/kessik-local/vision", "adapted", saved)
