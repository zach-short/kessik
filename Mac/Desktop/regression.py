"""Measure a saved adapter against the original control files, twice, without retraining."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import socket
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from check import records, summarize
from run import run


def require_offline():
    try:
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
    except PermissionError:
        return
    raise RuntimeError("Run the study under the network restriction")


def main():
    require_offline()
    prior, dest = (Path(arg).resolve() for arg in sys.argv[1:3])
    root = Path.home() / "Services/kessik-local/vision"
    dest.mkdir()
    os.environ["REACH_WORDS"] = str(prior / "words")
    shutil.copyfile(prior / "adapted/plan.safetensors", dest / "plan.safetensors")
    manifest = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in [
        *HERE.glob("*.py"), dest / "plan.safetensors", prior / "words"]}
    (dest / "source.json").write_text(json.dumps(manifest, indent=2) + "\n")
    results = []
    for suffix in ("", "-2"):
        folder = dest / ("adapted" + suffix)
        run(folder, "adapted", root, bind=sys.argv[3:] == ["--bind"])
        results.append(records(folder, prior / "suite/control"))
    print(summarize(results), flush=True)


if __name__ == "__main__":
    main()
