"""Independent application check for the four original single-object requests."""
import json
from pathlib import Path
import sys
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import transfer
from precision import decide
from regression import require_offline
from transfer_report import verify


def direct(worker, folder, goal, observed):
    # Both scene engines expose the same roles. Only named or unique roles qualify.
    record, edits = decide("Godot", worker, folder, goal, observed)
    if len(edits) == 1:
        action = edits[0]
        return record, (action.verb, action.old, action.new)
    return record, None


if __name__ == "__main__":
    require_offline()
    root = Path(sys.argv[1]).resolve()
    root.mkdir(parents=True, exist_ok=True)
    for case in json.loads((HERE/"extra.json").read_bytes()):
        if case["app"] != "Blender":
            continue
        folder = root/case["id"]
        folder.mkdir()
        with patch.object(transfer, "proposal", direct):
            result = transfer.scene(None, folder, case["goal"], case["document"])
        result["passed"] = transfer.score(result, case["expected"])
        (folder/"outcome.json").write_text(json.dumps(result, indent=2) + "\n")
        verify(folder, case, "Blender")
        print(case["id"], result["passed"], result["answer"], round(result["seconds"], 3), flush=True)
