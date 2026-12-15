"""Reopen private study documents after the run with the original, separate reader."""
import json
from pathlib import Path
import re
import subprocess
import sys

EXTENSIONS = {"rtf": "TextEdit", "pages": "Pages", "numbers": "Numbers"}


def verify_inventory(root):
    original = json.loads((root/"base/holdout.json").read_bytes())
    fresh = json.loads(Path(__file__).with_name("compound.json").read_bytes())
    expected = {(run, c["id"]) for run in ("three", "threeb", "compound")
                for c in (fresh if run == "compound" else original) if c["app"] in EXTENSIONS.values()}
    actual = {(run, p.parent.name) for run in ("three", "threeb", "compound")
              for p in (root/run/"transfer").glob("*/audit.txt")}
    if actual != expected:
        raise ValueError(f"Unexpected or missing documents {actual ^ expected}")
    print(len(actual), "documents match the case lists")


def audit(root):
    for run in ("three", "threeb", "compound"):
        for out in sorted((root/run/"transfer").glob("*/outcome.json")):
            case = out.parent
            if not (case/"observed.txt").exists():
                continue
            dest, = case.glob("Reach-*")
            if (dest.is_symlink() or not dest.resolve().is_relative_to(root)
                    or not re.fullmatch(r"Reach-[a-f0-9]{12}\.(rtf|pages|numbers)", dest.name)):
                raise ValueError("Unexpected study path")
            app = EXTENSIONS[dest.suffix[1:]]
            raw = subprocess.check_output(["/usr/bin/osascript", root/"apple.scpt", app, "read",
                                           dest, "", "", "0", "", ""], text=True, timeout=45)
            expected = json.loads(out.read_bytes())
            snapshot = raw.rstrip("\n")
            if snapshot != expected["after"] + "\n##" + "|".join(expected["fonts"]):
                raise ValueError(f"Disk mismatch in {run}/{case.name}")
            (case/"audit.txt").write_text(snapshot)
            print(run, case.name, "verified", flush=True)
    verify_inventory(root)


if __name__ == "__main__":
    audit(Path(sys.argv[1]).resolve())
