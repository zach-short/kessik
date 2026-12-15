"""Download only pinned public weights and processor data. Never send prompts or images."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys

MODELS = {
    "qwen": ("Qwen3-VL-2B-Instruct-4bit", "9c4f5209e57b31f4b9dfba735de3fb983739c9cc"),
    "tars": ("UI-TARS-1.5-7B-4bit", "cca0e360e25322cdf480cf841e301b6d55bce9e0"),
    "gta": ("GTA1-7B-4bit", "059b27a6bdb9776df1c0582c5c8aac5075fdb0f6"),
}


def fetch(folder, key):
    name, revision = MODELS[key]
    base = "https://huggingface.co"
    curl = ["curl", "-q", "-fsSL", "--proto", "=https", "--retry", "3", "--connect-timeout", "15"]
    folder.mkdir(exist_ok=True, parents=True)
    manifest = json.loads(subprocess.check_output(curl + [f"{base}/api/models/mlx-community/{name}/revision/{revision}?blobs=true"]))
    if manifest["sha"] != revision:
        raise ValueError("Check updated revision")
    for file in manifest["siblings"]:
        label = file["rfilename"]
        if Path(label).name != label or not label.endswith((".json", ".jinja", ".txt", ".safetensors")):
            continue
        path = folder / label
        part = folder / (label + ".part")
        if not path.exists():
            subprocess.run(curl + ["--max-time", "1200", "-C", "-", "-o", str(part),
                           f"{base}/mlx-community/{name}/resolve/{revision}/{label}"], check=True)
        source = path if path.exists() else part
        if source.stat().st_size != file["size"]:
            raise ValueError(label)
        with source.open("rb") as stream:
            if "lfs" in file:
                digest = hashlib.file_digest(stream, "sha256").hexdigest()
                if digest != file["lfs"]["sha256"]:
                    raise ValueError(label)
            elif hashlib.sha1(b"blob %d\0" % file["size"] + stream.read()).hexdigest() != file["blobId"]:
                raise ValueError(label)
        if source == part:
            source.rename(path)
        if label.endswith(".safetensors"):
            print(key, label, file["size"], "verified", flush=True)
    print(key, "ready", flush=True)


if __name__ == "__main__":
    for key in sys.argv[2:] or MODELS:
        fetch(Path(sys.argv[1]) / key, key)
