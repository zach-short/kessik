"""Independent disk checks for compound runs, using the archived Apple reader."""
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from audit_saved import EXTENSIONS
from precision_report import audit_apple, fresh_result
from transfer_report import load, verify


def cases(root, run):
    if run == "unseen":
        return load(root/"unseen.json")
    if run == "regression":
        return load(root/"regression.json")
    frozen = root/"original/Mac/Desktop"
    if (root/"workload.json").exists():
        tasks = load(root/"workload.json")
        if tasks != load(frozen/"complex.json"):
            raise ValueError("Workload differs from archived tasks")
        return tasks
    return load(frozen/"compound.json") + load(frozen/"compound_scene.json")


def reread(root, run, case):
    name = case["id"]
    folder = root/run/"transfer"/name
    if not re.fullmatch("[A-Za-z0-9-]+", name) or not folder.resolve().is_relative_to(root):
        raise ValueError("Invalid study directory")
    if case["app"] in EXTENSIONS.values():
        dest, = folder.glob("Reach-*")
        if (dest.is_symlink() or not re.fullmatch(r"Reach-[a-f0-9]{12}\.(rtf|pages|numbers)", dest.name)
                or EXTENSIONS[dest.suffix[1:]] != case["app"]):
            raise ValueError("Unexpected synthetic document")
        evidence = folder/"audit.txt"
        if not evidence.exists():
            raw = subprocess.check_output(["/usr/bin/osascript", root/"apple.scpt", case["app"], "read",
                                           dest, "", "", "0", "", ""], text=True, timeout=45)
            evidence.write_text(raw.rstrip("\n"))
        if not (folder/"outcome.json").exists():
            # Interrupted before observation. This counts as a failed request even
            # if the independent reader later finds the complete initial text.
            log = (root/(run+".log")).read_text()
            if ("-1712" not in log or "No app observation" not in log
                    or (folder/"commands.txt").read_text() != "waiting"
                    or (folder/"decision.json").exists() or (folder/"observed.txt").exists()
                    or evidence.read_text().rsplit("\n##", 1)[0] != case["document"]):
                raise ValueError("Missing outcome without matching timeout evidence")
            return dict(passed=False, interrupted=True, seconds=None, wall_seconds=None,
                        model_seconds=0, goal=case["goal"], original=case["document"])
    if "expected" in case:
        data = verify(folder, case, case["app"])
        if case["app"] in EXTENSIONS.values():
            audit_apple(folder, data)
        return data
    return fresh_result(folder, case)


def main():
    if not __debug__:
        raise RuntimeError("Enable verification assertions")
    root = Path(sys.argv[1]).resolve()
    for run in sys.argv[2:]:
        tasks = cases(root, run)
        ids = {c["id"] for c in tasks}
        actual = {p.name for p in (root/run/"transfer").iterdir() if p.is_dir()}
        if ids != actual or len(ids) != len(tasks):
            raise ValueError(f"Incomplete round {run} {ids ^ actual}")
        for task in tasks:
            result = reread(root, run, task)
            print(run, task["id"], "verified", "pass" if result["passed"] else "miss", flush=True)


if __name__ == "__main__":
    main()
