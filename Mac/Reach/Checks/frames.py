"""Read all encoded frames in order. Reject a static or reversed recording."""
import sys
from pathlib import Path

import cv2

log = Path(sys.argv[1])
names = [line[6:] for line in log.read_text().splitlines() if line.startswith("video test-")]
assert len(names) == 1 and Path(names[0]).name == names[0] and names[0].startswith("test-")
reader = cv2.VideoCapture(str(log.parent / names[0]))
samples = []
while True:
    ok, image = reader.read()
    if not ok:
        break
    blue, green, red = image[image.shape[0] // 2, image.shape[1] // 2]
    samples.append((round(reader.get(cv2.CAP_PROP_POS_MSEC)), int(red), int(blue)))
reader.release()
print("Frame time ms, red, blue", samples)
assert len(samples) >= 2 and samples[0][0] < samples[-1][0]
assert samples[0][1] > 178 and samples[0][2] < 77
assert samples[-1][2] > 178 and samples[-1][1] < 77
