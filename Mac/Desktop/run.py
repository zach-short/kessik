"""Kessik Reach desktop study. Run with run.sh."""
import base64
import hashlib
import io
import json
import os
from pathlib import Path
import socket
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from workload import EDITS, MARKS, NAMES


def exchange(child, prefix):
    for line in child.stdout:
        if line.startswith(prefix):
            return json.loads(line[len(prefix):])
    raise RuntimeError(f"Child exited with code {child.wait()}")


def send(child, record):
    child.stdin.write(json.dumps(record) + "\n")
    child.stdin.flush()


def warmup(worker, planned):
    if planned:
        send(worker, dict(goal="Make orange bold.", document="One orange."))
        return exchange(worker, "RESULT ")
    from PIL import Image, ImageDraw
    im = Image.new("RGB", (896, 672), "white")
    ImageDraw.Draw(im).rectangle((240, 200, 399, 279), fill="green")
    buf = io.BytesIO()
    im.save(buf, "PNG")
    send(worker, dict(image=base64.b64encode(buf.getvalue()).decode(), target="The green rectangle"))
    return exchange(worker, "RESULT ")


def child_process(args):
    return subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)


def run(folder, key, root, *, bind=False):
    folder.mkdir()
    records = []
    meta = dict(key=key)
    worker = None
    if key != "reference":
        planned = key in ("native", "adapted")
        args = [HERE / "planner.py", root / "models"] if planned else [HERE / "vision.py", key, root / "models"]
        if key == "adapted":
            args.append(folder.parent / "plan.safetensors")
            if bind:
                args.append("--bind")
                meta["bind"] = True
        worker = child_process([sys.executable, "-IB", *args])
        meta.update(exchange(worker, "RESULT "))
        meta["warmup"] = warmup(worker, planned)
    print(key, meta, flush=True)
    try:
        for app in ("apps", "labels"):
            with child_process([root / app / "bin/python", "-IB", HERE / "desktop.py",
                                app, folder, key]) as desktop:
                for _ in (EDITS if app == "apps" else MARKS):
                    result = exchange(desktop, "DESKTOP ")
                    while "image" in result or "document" in result:
                        send(worker, result)
                        send(desktop, exchange(worker, "RESULT "))
                        result = exchange(desktop, "DESKTOP ")
                    records.append(result)
                    print(key, result["name"], result["passed"], round(result["seconds"], 3),
                          result.get("stop", ""), flush=True)
                if desktop.wait():
                    raise RuntimeError("Desktop app failed")
    finally:
        if worker:
            worker.stdin.close()
            if worker.wait():
                raise RuntimeError("Model stopped unexpectedly")
    assert [r["name"] for r in records] == NAMES
    if key == "reference" and not all(r["passed"] for r in records):
        raise RuntimeError("Fix the control before measuring models")
    (folder / "run.json").write_text(json.dumps(dict(**meta, tasks=records), indent=2) + "\n")


def main():
    # Confirm the inherited network restriction without contacting any host.
    try:
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
    except PermissionError:
        pass
    else:
        raise RuntimeError("Requires the offline sandbox in run.sh")
    root, dest = (Path(arg).resolve() for arg in sys.argv[1:3])
    dest.mkdir(parents=True)
    scripts = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in HERE.glob("*.py")}
    (dest / "source.json").write_text(json.dumps(scripts, indent=2) + "\n")
    mode = sys.argv[3] if len(sys.argv) == 4 else "vision"
    if mode == "vision":
        run(dest / "control", "reference", root)
        keys = ["qwen", "tars", "gta"]
    elif mode in ("native", "adapted"):
        os.environ["REACH_WORDS"] = str(dest.parent / "words")
        if mode == "adapted":
            subprocess.run([sys.executable, "-IB", HERE / "adapter.py", root / "models", dest], check=True)
        keys = [mode]
    else:
        raise ValueError("Expected vision, native or adapted")
    for key in keys:
        run(dest / key, key, root)
    for key in reversed(keys):
        run(dest / (key + "-2"), key, root)


if __name__ == "__main__":
    main()
