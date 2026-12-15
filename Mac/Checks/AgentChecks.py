"""Synthetic local checks. Never read a real window."""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import mini_agent as mini

labels = ["Sync interval", "Pause task", "Share report", "Appearance", "Resume preview", "Review calendar changes"]
cases = [("Where do I change how often it refreshes?", 0), ("Temporarily stop my job", 1),
         ("How do I change the color theme?", 3), ("Start the preview again", 4),
         ("Change the credit card", -1), ("Check the edits to my schedule", 5)]
for question, answer in cases:
    start = time.monotonic()
    value = mini.point(question, labels)
    print(answer, value, round(1000*(time.monotonic() - start)), flush=True)
    assert value == answer
for color in [((24,33,47), (64,161,255)), ((64,161,255), (24,33,47))]:
    groups = [(rgb, [42] if rgb[2] == 255 else list(range(255))) for rgb in color]
    assert mini.decide(groups) == 42
print("Local pointing and color checks passed")
