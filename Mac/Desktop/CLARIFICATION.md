# Reach clarification on disposable documents

When Vera sews dresses and Sage sews suits, Reach asks "Which tailor do you
mean, Vera or Sage?" It withholds both the pickup change and the font change.
The single-turn planner returns a stop with the question. The offline
[Request](clarification.py) can also accept an answer or cancel the request.

Keep one Request per conversation turn that starts a group. Call `start()`
once and keep that object with the question. Route a reply to `answer(name)`
on that same object. A reply must name one offered person. Call `cancel()`
to discard the question. A change to the document ID, text or fonts requires
a new request. A valid reply consumes the question before the save attempt.
Reach reports changes only after it reads back the complete expected state.

Only the disposable test store implements the save contract. A future adapter
must compare the ID and original snapshot and save the whole group in one
operation. The preview has no edit controls. Pending questions do not survive
a restart. The grammar handles one ambiguous role in simple English rosters.
It uses a limited list of activities, regular verb forms and literal descriptions.
It can miss synonyms or stop on unrelated prose. General language understanding
and live document safety remain unverified.

## Offline check

Run from the repository root with Python 3.10 or later.

~~~sh
python3 -IB -m unittest discover -s Mac/Desktop -p 'test_*.py'
~~~

[The fixed comparison](test_role_gate.py) pairs four clear requests with four
ambiguous ones. A selector always returns the last person. The same first
turns run against the old and new planners. The grader checks the question
and reopens the saved bytes to check every word and font. Only the grader
knows which requests need a question and what should be saved.

| Planner | Correct first decisions | Correct saved states | Extra questions | Early writes | Seconds for eight |
| --- | ---: | ---: | ---: | ---: | ---: |
| 8f5dfb5 | 4/8 | 4/8 | 0 | 4 | 0.001176 |
| Revised | 8/8 | 8/8 | 0 | 0 | 0.001729 |
| Repeat | 8/8 | 8/8 | 0 | 0 | 0.001720 |

The timer covers reading the fixture, planning and any first save. It excludes
setup, grading and the reply. These short runs support no speed claim. The
[Apple study](APPLE.md) and its failures remain unchanged.

To reproduce the failing control, run this from the repository root. The
command uses the old planner with the current offline test and prediction code.

~~~sh
cd Mac/Desktop
python3 -IB - <<'PY'
from pathlib import Path
import subprocess, sys, tempfile
with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    (root / "intent.py").write_bytes(subprocess.check_output(
        ["git", "show", "8f5dfb5:Mac/Desktop/intent.py"]))
    check = root / "test_role_gate.py"
    check.write_bytes(Path(check.name).read_bytes())
    sys.exit(subprocess.call([sys.executable, "-B", check],
                             env={"PYTHONPATH": str(Path.cwd())}))
PY
~~~

[Conversation checks](test_clarification.py) cover a four-edit reply, a third
candidate, changed roles, canceled and repeated replies, a competing save and
a failed readback. A separate check replays 13 existing role requests with
fixed selectors. Eleven match their saved targets and two ask for a name.
The checks use temporary text and font records. They do not run models or apps.
