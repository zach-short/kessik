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


reader = source.with_name("ProjectBoard.swift").read_text().split('static let probe = #"""', 1)[1].split('"""#', 1)[0]
with tempfile.TemporaryDirectory() as temp:
    home = Path(temp).resolve()
    repo = home / "Developer" / "sample"
    (repo / ".git").mkdir(parents=True)

    def rows(number=0, refused=False):
        result = subprocess.run([sys.executable, "-I", "-S", "-c", reader, str(repo), str(number)],
                                env=dict(os.environ, HOME=str(home)), capture_output=True)
        if refused:
            assert result.returncode and not result.stdout
            return
        assert result.returncode == 0
        return json.loads(result.stdout)["rows"]

    rows(refused=True)
    board = repo / "PASSOFF.md"
    outside = home / "fixture"
    outside.write_text("private")
    board.symlink_to(outside)
    rows(refused=True)
    board.unlink()
    os.link(outside, board)
    rows(refused=True)
    board.unlink()
    section = "| # | Task | Status | Model | Lane | Waits on | Files it owns |\n| 15 | Test | OPEN | Light | A | 12 | test.py |\n"
    board.write_text("~~~\n" + section + "~~~\n" + section + "| 16 | Test the parser | HELD | Light | B | - | parse.py |\n")
    folder = repo / "passoff"
    folder.mkdir()
    prompt = folder / "15-test.md"
    prompt.symlink_to(outside)
    assert len(rows()) == 2 and rows(15)[0]["waits"] == "12" and not rows(15)[0]["prompt"]
    assert rows(16)[0]["status"] == "HELD" and not rows(17)
    prompt.unlink()
    prompt.write_text("Only on request")
    assert rows(15)[0]["prompt"] == prompt.read_text() and not rows()[0]["prompt"]
    (folder / "15-duplicate.md").write_text("Wrong file")
    assert not rows(15)[0]["prompt"]
    board.rename(folder / "README.md")
    assert len(rows()) == 2
    board.write_bytes(b"x" * 800000)
    rows(refused=True)
    print("Board index, row details, alternate board, file isolation and limits passed")
