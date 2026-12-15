"""Run the suite without binding a port, including the reconnect assertions.

Replace only the original process fixture transport with private files.
Run from Tools/team with TMPDIR inside the private workspace.
"""
import json
from pathlib import Path
import sys
import threading
import unittest
from unittest.mock import patch

import test_agent

FAKE = '''
def infer(model, messages):
    directory = CONFIG.parent
    with (directory / "calls").open("a") as log:
        print(json.dumps(dict(model=model["model"], messages=messages)), file=log)
    deadline = time.monotonic()+5
    while not (directory / "released").exists():
        if time.monotonic() > deadline:
            raise ValueError
        time.sleep(0.01)
    if model["model"] == "busy":
        raise BlockingIOError
    if model["model"] == "lead":
        return json.dumps(dict(route="code", answer="lead answer"))
    return "specialist answer"


'''


def file_fixture(test):
    home = test.home

    class Release(threading.Event):
        def set(self):
            (home/"released").touch()
            super().set()

    class Calls:
        def __getitem__(self, index):
            return json.loads((home/"calls").read_text().splitlines()[index])

    test.release = Release()
    test.calls = Calls()
    test.addCleanup(test.release.set)
    marker = "def answer(team, messages, call=infer):"
    code = test.entry.read_text()
    assert code.count(marker) == 1
    test.entry.write_text(code.replace(marker, FAKE+marker))
    common = dict(port=15151, context=20000)
    data = dict(lead=dict(model="lead", **common), workers=[
        dict(model=name, skills=["code"], **common) for name in ["busy", "ready"]])
    test.entry.with_name("team.json").write_text(json.dumps(data))


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv)>1 else ".").resolve()
    with patch.object(test_agent.Agent, "start_server", file_fixture):
        suite = unittest.defaultTestLoader.discover(str(folder))
        result = unittest.TextTestRunner(verbosity=2).run(suite)
    sys.exit(not result.wasSuccessful())
