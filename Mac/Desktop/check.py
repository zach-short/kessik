"""Recompute results from disk. Reject changes to tasks, starting screens or inputs."""
import hashlib
import json
from pathlib import Path
import statistics
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from workload import EDITS, MARKS, NAMES, TIMEOUT


def records(folder, baseline):
    report = json.loads((folder / "run.json").read_text())
    control = json.loads((baseline / "run.json").read_text())["tasks"]
    assert [task["name"] for task in report["tasks"]] == NAMES == [t["name"] for t in control]
    assert (folder / "Checklist.png").read_bytes() == (baseline / "Checklist.png").read_bytes()
    assert (folder / "boxes.json").read_bytes() == (baseline / "boxes.json").read_bytes()
    boxes = json.loads((baseline / "boxes.json").read_bytes())
    for index, (task, original) in enumerate(zip(report["tasks"], control)):
        directory = folder / task["name"]
        assert original["passed"] and task["goal"] == original["goal"]
        assert task == json.loads((directory / "result.json").read_text())
        assert 0 < task["seconds"]
        for step, prediction in enumerate(task["steps"]):
            image = (directory / f"{step}.png").read_bytes()
            assert hashlib.sha256(image).hexdigest() == prediction["sha256"]
        assert (directory / "0.png").read_bytes() == (baseline / task["name"] / "0.png").read_bytes()
        if index < len(EDITS):
            outcome = (directory / "Checklist.md").read_bytes() == EDITS[index].expected
        else:
            _, label, _, word = MARKS[index - len(EDITS)]
            x, y, w, h = boxes[word]
            dest = directory / "Checklist.json"
            outcome = False
            if dest.exists():
                annotation = json.loads(dest.read_text())
                shapes = annotation["shapes"]
                assert task["shapes"] == shapes and annotation["imagePath"] == "Checklist.png"
                if len(shapes) == 1 and shapes[0]["shape_type"] == "point":
                    point, = shapes[0]["points"]
                    outcome = (shapes[0]["label"] == label and x <= point[0] < x+w and y <= point[1] < y+h)
        assert task["passed"] == (outcome and task["seconds"] <= TIMEOUT and "stop" not in task), task
    return report


def read(root, key):
    child = root / ("suite" if key in ("qwen", "tars", "gta") else key)
    return [records(child / (key + suffix), root / "suite/control") for suffix in ("", "-2")]


def summarize(runs):
    total = [t for r in runs for t in r["tasks"]]
    good = [t for t in total if t["passed"]]
    return dict(
        completed=[sum(t["passed"] for t in r["tasks"]) for r in runs],
        success_ms=round(1000*statistics.median(t["seconds"] for t in good)) if good else None,
        elapsed=round(sum(t["seconds"] for t in total), 3),
        calls=sum(1 if "plan" in t else len(t["steps"]) for t in total),
        all_ms=round(1000*statistics.median(t["seconds"] for t in total)),
        misses=[t["name"] for t in total if not t["passed"]]
    )


if __name__ == "__main__":
    root = Path(sys.argv[1])
    for key in sys.argv[2:] or ("qwen", "tars", "gta"):
        print(key, summarize(read(root, key)))
