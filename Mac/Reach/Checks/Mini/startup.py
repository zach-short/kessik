"""Time the same packaged reference after a fixed 1.2 s reading interval."""
import os
import select
import subprocess
import sys
import time
from pathlib import Path

out = Path("build/91503").resolve()
base = out / "freefall-before" if sys.argv[1:] == ["before"] else out
helper = base / "Reach.app/Contents/Resources/Handoff/handoff.py"
python = Path.home() / "Services/kessik-local/vision/env/bin/python"
env = dict(HOME=str(Path.home()), TMPDIR=str(out / "tmp"), PATH="/usr/bin:/bin")
args = ["EADDRINUSE", "ChatGPT", "brief"]
clock = time.monotonic
for warm in ([False, False] if base != out else [False, True, False, True]):
    cmd = ["/usr/bin/sandbox-exec", "-p",
           "(version 1)(allow default)(deny network*)(allow network* (local unix-socket))",
           python, "-IBu", helper, *(["--standby"] if warm else ["--reference", *args])]
    start = clock()
    time.sleep(.12 if warm else 1.2)
    if not warm:
        click = clock()
    with subprocess.Popen(cmd, cwd=helper.parent, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
        if warm:
            assert not select.select([p.stdout], [], [], max(0, 1.2 - (clock() - start)))[0]
            click = clock()
            p.stdin.write(("\t".join(args) + "\n").encode())
            p.stdin.flush()
        assert select.select([p.stdout], [], [], 12)[0] and os.read(p.stdout.fileno(), 1) == b"\x01"
        end = clock()
        p.stdin.close()
        assert p.wait(timeout=8) == 0
        print("warm" if warm else "cold", "click to ready and including dwell ms",
              round((end-click)*1000, 1), round((end-start)*1000, 1))
