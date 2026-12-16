import runpy
from pathlib import Path

suite = runpy.run_path(str(Path(__file__).with_name("questions.py")))
case = suite["case"]
birch = dict(name="Birch", terminal=["PASS Region tags", "ERROR: Thumbnail size", "PASS Audit"],
             chrome=["Region tags", "Load the province list.", "Thumbnail size", "Export at half scale."])
larch = dict(name="Larch", terminal=["PASS Thumbnail size", "Region tags failed"],
             chrome=["Region tags", "Replace the district map.", "Storage", "Archive once a year."])
projects = [birch, larch]

case("what", "What error did the last run report?", "answered",
     ["ERROR: Thumbnail size"], ["Audit"], [birch], ["iTerm20"])
case("recovery", "How do we fix the error shown in the console?", "answered",
     ["Export at half scale."], ["province"], [birch], ["iTerm20", "Chrome0"])
case("misspelled-topic", "Look up Regoin tags in the docs", "answered",
     ["Replace the district map."], ["Storage", "PASS"], [larch], ["Chrome0"])
case("wrong-check", "Did the storage test fail?", "blocked", ["iTerm2"],
     ["Region tags failed"], [larch], ["iTerm20"])
case("passing", "Can I see the build status?", "answered",
     ["PASS Thumbnail size", "Region tags failed"], projects=[larch], reads=["iTerm20"])
case("no-guide", "Where is the relevant section for this problem?", "blocked",
     ["Chrome"], ["Export"], [dict(birch, chrome=[])], ["iTerm20", "Chrome0"])
case("side-effect", "Delete the failed job and rerun it", "blocked", ["support"],
     projects=[larch], reads=[])
case("alternate", "What went sideways with the tests?", "answered",
     ["Region tags failed"], projects=[larch], reads=["iTerm20"])
case("missing-destination", ["Find Region tags", "Draft a handoff", "ChatGPT"], "preview",
     ["ChatGPT", "Load the province list."], ["Thumbnail size"], [birch], only="mac")
case("corrected-source", ["What went wrong?", "How should I fix it?", "Larch instead"], "answered",
     ["Replace the district map."], ["half scale"], projects, only="mac")
case("redirect", "What happened in Birch?", "answered", ["Region tags failed"],
     ["Thumbnail size"], projects, ["iTerm21"], event=dict(messages=[dict(text="Actually use Larch instead")]),
     only="operator")
case("no-read-after-cancel", "Which check failed?", "stopped", projects=[birch],
     reads=[], event=dict(messages=["Stop"]), only="operator")

suite["run"](suite["OUT"])
