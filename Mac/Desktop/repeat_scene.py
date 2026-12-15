"""Apply the four existing scene decisions in Blender. Never count these as new tasks."""
import json
from pathlib import Path
import shutil
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from regression import require_offline
from transfer import scene, score

if __name__ == "__main__":
    require_offline()
    root = Path(sys.argv[1]).resolve()
    for case in json.loads((HERE / "extra.json").read_text()):
        if case["app"] != "Blender":
            continue
        folder = root / case["id"]
        folder.mkdir()
        original = root / case["id"].replace("Blender", "Godot")
        shutil.copyfile(original/"decision.json", folder/"decision.json")
        result = scene(None, folder, case["goal"], case["document"])
        result["passed"] = score(result, case["expected"])
        result["replay"] = True
        (folder/"outcome.json").write_text(json.dumps(result, indent=2) + "\n")
        print(case["id"], result["passed"], flush=True)
