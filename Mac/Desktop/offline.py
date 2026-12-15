"""Confirm that the local planner cannot use IP networking before loading weights."""
import os
from pathlib import Path
import sys

if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from regression import require_offline
    require_offline()
    os.execv(sys.executable, sys.argv[1:])
