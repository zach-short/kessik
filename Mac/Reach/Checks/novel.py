"""New project and phrasing after the initial CLI release."""
import json
import subprocess
from pathlib import Path

binary = Path("build/91503/Reach.app/Contents/MacOS/Reach")
projects = [
    dict(name="Linden", terminal=["PASS linter", "Archive signatures failed", "0 tests skipped"],
         chrome=["Index", "Getting started", "Archive signatures", "Verify the certificate chain.", "Other"]),
    dict(name="Maple", terminal=["[FAIL] Relay health", "PASS rotation"],
         chrome=["Relay health", "Check the local socket.", "Index"])
]


def replay(*requests):
    result = subprocess.run([binary, "--json"], check=True, capture_output=True,
                            input=json.dumps(dict(projects=projects, requests=requests)).encode())
    return json.loads(result.stdout)


a, b, c, d = replay("Locate the corresponding section and prepare a ChatGPT handoff",
                    "switch projects", "omit the guide", "cancel")
assert a["destination"] == "ChatGPT" and a["body"] == (
    "Linden | Archive signatures failed\nArchive signatures - Verify the certificate chain.\n"
    "Next step: isolate the cause and rerun the check.")
assert b["project"] == "Maple" and b["body"] == (
    "Maple | [FAIL] Relay health\nRelay health - Check the local socket.\n"
    "Next step: isolate the cause and rerun the check.")
assert c["body"] == "Maple | [FAIL] Relay health\nNext step: isolate the cause and rerun the check."
assert not d.get("body")
a, b = replay("Where is Getting started in Chrome?", "focus Maple terminal")
assert a["body"] == "Getting started - Archive signatures"
assert b["windowProposal"] == "iTerm2" and b["project"] == "Maple" and not b.get("body")
print("Six additional states checked")
