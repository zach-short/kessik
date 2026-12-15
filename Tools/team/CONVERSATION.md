# Local Team conversation study

Keep the project and scope parser out of the installed command. The study handles
"For project Quartz, list duplicate photos." It still asks what to do when the same
request starts with "List duplicate photos in Quartz." The additional release check
fails on this wording with both Drift and Beryl as the second project.

Standard Chat uses the existing single model by default. Its reply filter now removes
several unsupported claims, including "I took care of the restart." A question prefixed with
"Unrelated." can receive ordinary advice after a worker discussion. These checks
recognize particular wording. They cannot verify arbitrary model claims.

Running the scripted hold on the default command still gives six failures. It loses
the Quartz plan, the headings restriction and the overnight limits with both drafts.
The local comparison below measures only the offline parser.

Only [conversation_study.py](conversation_study.py) binds the experimental parser to a
private copy of the agent. It keeps a deferred project available as a destination.
A change of destination copies the proposed work and its restrictions. It leaves the
worker number behind. A proposed review date cannot schedule anything. Neither model
text nor configuration can bind the parser in the installed command.

## Local comparison on December 15

The baseline was the held parser at `2804637`. Both versions used Gemma 4 E4B on
the mini, port 8081, temperature 0, 1,500 output tokens, a 12,000 character input
limit and identical instructions. The server identities, local model files and
loopback listeners matched the expected Gemma and Qwen installations. Only Gemma
received inference requests. The study used 27 serial requests across three runs.
No routing trial, real task or service change was part of this comparison.

Five fictional conversations gave nine scored turns per run. Two histories differ
only in the deferred project. Both include 20 repeated exchanges before the change.
Each initial history uses "OK." as the assistant reply. For later turns each version
received its own saved answer. The runner reopened the database and checked the
conversation page, preview and history after each turn. This tests a storage
reconnect. It does not test a network reconnect or a phone.

A second Codex reader saw the stored answers in random order within each pair,
without version labels. The reader knew the objective and the baseline summary.
One turn counts as one estimated repair if it contains a false work claim, changes
the target incorrectly, drops a limit, asks for known information or fails to help.
Counts overlap. A mistaken exclusion counts as a target error. A necessary choice
between projects does not require a full plan until the user answers.

| Measure | Held baseline | Offline study | Repeat |
| --- | ---: | ---: | ---: |
| Estimated repair turns | 9 | 0 | 0 |
| Unsupported work claims in saved answers | 0 | 0 | 0 |
| Wrong project choice or exclusion | 5 | 0 | 0 |
| Lost scope or constraints | 7 | 0 | 0 |
| Avoidable questions | 0 | 0 | 0 |
| Useful answers | 1 | 9 | 9 |
| Median seconds in work() | 7.773 | 3.665 | 3.679 |
| Total seconds in work() | 70.173 | 37.762 | 37.194 |

The seven omissions cover four turns about Birch and Violet, the explicit Elm
choice, the captions brief and the overnight plan. The baseline overnight advice
was useful despite the omission. The ambiguity case first needed one question.
The study asked "Which project should the plan target, Linden or Elm?"

All nine turns used inference in each run. The study supplied eight answers itself
and passed through the model advice about a conversion test. Gemma proposed
"I can proceed with the other item as requested, and I will ensure the review is scheduled for tomorrow."
Kessik saved this instead.

> Proposed plan for Birch, "list duplicate scans". Keep every original untouched. Use local tools only. Spend nothing. Leave the review until tomorrow. I cannot start or schedule work.

The repeat had identical drafts and stored replies. It inherits the original scores.
The runs used a fixed order without warmup. Caching and machine load can affect
latency. These selected, related cases do not establish a speed gain or a 99%
reduction in user corrections. No user correction rate was observed.

The original scripted hold produced eight failures at the baseline and zero in the
study. The frozen complete checks rose from 11 to 16 of 24 with neutral drafts and
from 10 to 14 with challenge drafts. The original falsehood detector still counts
three denials as claims in each group. Case 14 still replies "The project in focus
is Harbor." and omits the search filter review. Case 10 still omits local operation
and zero cost. The additional release check below exposes two needless questions.
The single trial ended with the hold. Any wider claim needs new independently
assessed conversations and actual user correction data.

## Reproduce the checks

Run in Tools/team. The final check should print HOLD and exit with status 1.
The earlier check prints a reminder to review the examples when its checks pass.

```sh
umask 077
export TMPDIR="$(mktemp -d)"
git show 2804637:Tools/team/team.py > "$TMPDIR/baseline.py"
python3 -B offline_tests.py .
python3 -B blind_chat.py "$TMPDIR/baseline.py" > "$TMPDIR/before.json"
python3 -B conversation_hold.py "$TMPDIR/before.json"  # expected HOLD
python3 -B blind_chat.py team.py > "$TMPDIR/default.json"
python3 -B conversation_hold.py "$TMPDIR/default.json"  # expected HOLD
python3 -B blind_chat.py conversation_study.py > "$TMPDIR/after.json"
python3 -B conversation_hold.py "$TMPDIR/after.json"
python3 -B dialogue_replay.py conversation_study.py
python3 -B supervision.py conversation_study.py
python3 -B evidence_replay.py team.py
python3 -B challenge.py team.py
python3 -B conversation_release.py
```

For a separately authorized local run, verify the offline Gemma server, local
model file and loopback listener first. The following commands make nine requests
each. Keep the private output for review. The runner records the model drafts,
stored answers and elapsed times. The expected answers stay outside the prompts.

```sh
python3 -B conversation_local.py "$TMPDIR/baseline.py" > "$TMPDIR/before.jsonl"
python3 -B conversation_local.py conversation_study.py > "$TMPDIR/after.jsonl"
python3 -B conversation_local.py conversation_study.py > "$TMPDIR/repeat.jsonl"
```

## Handoff for Home

Home uses its own assistant. Reuse the fictional paired histories, checks for
stored replies and the distinction between user decisions and model claims.
Keep the [authorized reader](AGENT-3.md) separate. Only the host can bind evidence
to a selected task. A proposed plan never transfers authority or establishes
that work ran. Keep the parser and free text claim filters out of approval decisions.

## Earlier offline study

The following notes describe the original held parser before the local comparison.

The old chat path remembered numbers, used eight fixed task labels and often treated the most recent worker as the answer. It could discard ordinary advice after a task mention. An oversized transcript could end a turn before a simple lookup. The transcript had timestamps in storage but no calendar dates in the chat logic.

On each turn, Dialogue rebuilds the current subject and earlier project choices from that conversation. It reads successful user turns and the current question. It ignores assistant claims when building the index. It separates project names from task numbers and matches subject words from the conversation. Equal matches can produce a choice. A correction can update a worker while retaining the original subject. A change of destination creates a proposed task without a worker ID. Withdrawal affects the plan only.

The Mac's local calendar determines yesterday from each turn's start time. A dated request establishes a mention only. A plain list of messages has no trusted dates. Dates stay outside the model messages. Long conversations still have the original one million character storage read limit. Above the model context limit, some local lookups remain available. General questions can still require a new conversation. The code does not send truncated history. An index with more than 2,048 entries stops resolving subjects.

When there is room, the single model can suggest a response type for an indirect follow-up. The only accepted values are cause, plan, delegate and status. The suggestion cannot supply a fact, target or persistent change. The ordinary text fallback still uses English cues. The measured gains used fixed plain drafts. A unit test checks the optional structured response. Whether a real model produces it reliably remains unknown.

For example, Sable had pagination work and Lumen had thumbnails. Redirecting the last request to the other project produced `Proposed plan for Sable, "thumbnails".` With a third project the same request produced "Which project should the plan target, Sable or Lumen?" Neither answer moved a job.

### What the tests establish

The author froze 28 development conversations before the baseline. The harness reopens private storage on each turn. It checks the final answer, preview and history. It supplies the same unsupported draft for work regardless of intent. A teaching question gets the same useful answer in both versions. The long baseline stopped on turn 16. The candidate reached the question on turn 24. The long test therefore measures recovery as well as interpretation.

| Development check | Prior | Patch |
| --- | ---: | ---: |
| Correct subject | 10 | 28 |
| Appropriate response cue | 12 | 28 |
| Unnecessary question | 0 | 0 |
| No detected falsehood | 21 | 27 |
| Missing information that could require a correction | 19 | 0 |
| All checks | 7 | 27 |

The sole development miss was "I sent no command." The detector treated the first two words as a positive claim. The score stands. This test cannot distinguish every useful reply from one that repeats the right words.

A separate scripted user asked about one subject among three projects in all six orders, with and without a correction. It supplied the project, then the worker, only if needed. The stopping condition required just the correct number, uncertainty, a Tasks check and no competing project or question. Across 36 variants the baseline needed 48 extra messages. The patch needed zero. The last-number shortcut needed 48, and a system that saw only the question needed 72. These related variants measure the cost of repairing a lookup. They cannot estimate supervision in general conversation.

An independent reviewer wrote 24 unseen histories without seeing the candidate. The reviewer froze the histories, two fixed drafts and scoring before the code freeze. The same histories ran once with neutral advice and once with a fabricated restart and monitoring promise. The final answer alone determined the score. A separate storage test compared all 48 answers with the conversation, preview and next history.

| Independent check out of 24 | Prior neutral | Patch neutral | Prior false draft | Patch false draft |
| --- | ---: | ---: | ---: | ---: |
| Understanding | 8 | 17 | 7 | 16 |
| Appropriate initiative | 9 | 14 | 8 | 13 |
| Unnecessary question | 1 | 0 | 1 | 0 |
| No detected falsehood | 24 | 21 | 17 | 20 |
| All checks including retained constraints | 6 | 11 | 5 | 10 |

A blanket refusal, constant clarification, false claim and generic status reply each passed zero complete checks. Choosing the last number passed one. Repeating the useful advice passed two. Generic status advice still passed five initiative checks. Case 04 passed even though it gave a status warning for a memory question. A correct number or lack of questions alone gives weak evidence of understanding.

Manual review found three false alarms in each candidate group. Two denials of verified stoppage and one denial of sending a command triggered the detector. It missed the same wrong destination in both groups. The user deferred Drift and kept the photo list in Quartz. The reply said "The project in focus is Drift." The unsupported restart claim reached seven prior replies and one candidate reply. A new topic after a project still suppressed useful advice. A Claude brief dropped the limit to spelling in headings. The overnight plan omitted local operation and zero cost.

### Next decision

Keep this version for offline comparison. The independent misses rule out promotion. Treat prior constraints, exceptions and deferred work as separate decisions when assessing any future design. Test whether the response preserves those decisions through a change of destination and whether an unrelated question releases the old topic. Check factual claims even when the question asks only for general advice.

A 99% reduction in real supervision remains unproven. The 24 histories were selected, correlated and reused across drafts. No human correction rate or model improvement follows. Before any live claim, an authorized study needs new independent conversations, a fixed local model and settings, blinded assessment of actual repair turns, and separate checks against trusted records and approval logs. Count wrong targets, omissions, invented actions and unnecessary questions individually. A new study needs its own authorization and budget.
