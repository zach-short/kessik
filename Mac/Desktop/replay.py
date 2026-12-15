"""Verify the saved model outputs against fresh app instances without new inference."""
import base64
import hashlib
import os
from pathlib import Path
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from check import read
from run import child_process, exchange, send
from workload import EDITS


def replay(root, name, run):
    with tempfile.TemporaryDirectory() as scratch:
        output = Path(scratch)
        for app, tasks in (("apps", run["tasks"][:len(EDITS)]), ("labels", run["tasks"][len(EDITS):])):
            with child_process([root / app / "bin/python", "-IB", HERE / "desktop.py",
                                app, output, name]) as child:
                for task in tasks:
                    for index, expected in enumerate([task["plan"]] if "plan" in task else task["steps"]):
                        request = exchange(child, "DESKTOP ")
                        if "plan" in task:
                            assert request == {"goal": task["goal"], "document": expected["document"]}
                        else:
                            assert expected["target"] == request["target"]
                            assert hashlib.sha256(base64.b64decode(request["image"])).hexdigest() == expected["sha256"]
                            # Labelme clears its startup message after 500 ms. Match that UI state.
                            if app == "labels" and index == 0:
                                time.sleep(0.5)
                        send(child, expected)
                    actual = exchange(child, "DESKTOP ")
                    for field in ("name", "goal", "stop", "passed", "shapes", "selected"):
                        assert actual.get(field) == task.get(field), (name, task["name"], field)
                assert child.wait() == 0
        print("Verified", name, len(run["tasks"]), flush=True)


if __name__ == "__main__":
    base = Path.home() / "Services/kessik-local/vision"
    directory = Path(sys.argv[1]).resolve()
    os.environ["REACH_WORDS"] = str(directory / "words")
    for name in ("qwen", "tars", "gta", "native", "adapted"):
        for run in read(directory, name):
            replay(base, name, run)
