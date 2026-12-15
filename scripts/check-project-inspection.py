"""Run the Mac command from ProjectInspection against a disposable checkout."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


source = Path(__file__).resolve().parents[1] / "Kessik/Features/Assistant/ProjectInspection.swift"
probe = source.read_text().split('static let probe = #"""', 1)[1].split('"""#', 1)[0]


def inspect(home, repo):
    output = subprocess.check_output([sys.executable, "-I", "-S", "-c", probe, str(repo)],
                                     env=dict(os.environ, HOME=str(home)), text=True)
    assert "private" not in output and str(home) not in output
    return json.loads(output)


with tempfile.TemporaryDirectory() as temp:
    home = Path(temp).resolve()
    repo = home / "Developer" / "sample"
    logs = repo / ".git" / "logs"
    logs.mkdir(parents=True)
    board = repo / "PASSOFF.md"
    board.write_text("""| 4 | Test multiplayer | HELD | Default | B | - |
| 5 | Test chat | OPEN | Default | B | 4 |
| 6 | Fix startup | DONE | Default | B | - |
~~~
| 7 | Test navigation | OPEN | Default | B | - |
~~~
| 8 | Make every minigame run smoothly on Windows and Mac | `OPEN` | Default | A | - |
""")
    todo = repo / "TODO.md"
    todo.write_text("- [ ] Test recovery for private user\n- [x] Fix flaky tests\n- [ ] Chat on hold\n")
    now = int(time.time())
    head = logs / "HEAD"
    head.write_text(f"private {now} +0000\tcommit: Change the lobby music\n"
                    f"private {now} +0000\tcommit: Fix audio in the lobby\n"
                    f"private {now} +0000\tcheckout: moving to chat\n"
                    f"private {now - 15 * 86400} +0000\tcommit: Improve startup\n")
    assert inspect(home, repo) == {"flags": ["board"], "evidence": [
        ["board", 8, "minigames", "both"], ["board", 0, "recovery", "all"],
        ["commit", 2, "lobby_audio", "all"]]}
    for file in (board, todo, head):
        outside = home / file.name
        file.rename(outside)
        file.symlink_to(outside)
    assert inspect(home, repo) == {"flags": [], "evidence": []}
    board.unlink()
    board.write_text("| 1 | Chat | OPEN | Default | B | - |\n" + "x" * 262144)
    assert inspect(home, repo)["evidence"] == []
    print("Project inspection passed")
