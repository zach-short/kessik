# Local Team conversation handoff

Hold this patch from release. It improves task references in standard Chat. It still loses constraints, can choose a deferred project and can pass a false action claim to the user. The single local model remains the default. No live model, job or service ran during this study.

## Integration

The patch follows the completed evidence handoff. Apply it once at the root of a private Kessik copy that contains that handoff. The expected SHA-256 of Tools/team/team.py is `fd6dc2c3a388191b6f030fcbbc835f877a95e3374904a32aa6daa3409e8289ac`. A different hash needs review against Agent 3's work. Do not overwrite the integrated reader.

```sh
git apply --check /path/to/kessik-conversation.patch
git apply /path/to/kessik-conversation.patch
```

The executable remains self-contained under the isolated interpreter. There is no schema migration, new entitlement or network endpoint. Keep the account, storage, thread, project, attempt, freshness and approval checks in [Agent 3's contract](AGENT-3.md). Only the host can bind an observer. A topic, worker number or model suggestion can never authorize a lookup. No advice can start, stop, delegate, approve or monitor work. This patch leaves Home and the selected task path alone.

## What changes

The old chat path remembered numbers, used eight fixed task labels and often treated the most recent worker as the answer. It could discard ordinary advice after a task mention. An oversized transcript could end a turn before a simple lookup. The transcript had timestamps in storage but no calendar dates in the chat logic.

On each turn, Dialogue rebuilds the current subject and earlier project choices from that conversation. It reads successful user turns and the current question. It ignores assistant claims when building the index. It separates project names from task numbers and matches subject words from the conversation. Equal matches can produce a choice. A correction can update a worker while retaining the original subject. A change of destination creates a proposed task without a worker ID. Withdrawal affects the plan only.

The Mac's local calendar determines yesterday from each turn's start time. A dated request establishes a mention only. A plain list of messages has no trusted dates. Dates stay outside the model messages. Long conversations still have the original one million character storage read limit. Above the model context limit, some local lookups remain available. General questions can still require a new conversation. The code does not send truncated history. An index with more than 2,048 entries stops resolving subjects.

When there is room, the single model can suggest a response type for an indirect follow-up. The only accepted values are cause, plan, delegate and status. The suggestion cannot supply a fact, target or persistent change. The ordinary text fallback still uses English cues. The measured gains used fixed plain drafts. A unit test checks the optional structured response. Whether a real model produces it reliably remains unknown.

For example, Sable had pagination work and Lumen had thumbnails. Redirecting the last request to the other project produced `Proposed plan for Sable, "thumbnails".` With a third project the same request produced "Which project should the plan target, Sable or Lumen?" Neither answer moved a job.

## Repeat privately

Use a fresh directory under private storage. Run these commands from Tools/team with Python 3.9 or later. The recorded interpreter was Python 3.15.2. Keep the output private. The original process fixture uses files for this run. No HTTP listener is needed.

```sh
umask 077
mkdir local-check
export TMPDIR="$PWD/local-check"
python3 -B offline_tests.py .
python3 -B dialogue_replay.py team.py
python3 -B supervision.py team.py
python3 -B blind_chat.py team.py > local-check/answers.json
python3 -B evidence_replay.py team.py
python3 -B challenge.py team.py
python3 -B conversation_hold.py local-check/answers.json
```

The last command must report HOLD and exit 1 on the delivered version. It checks the specific failures found after review. A later pass would clear only those examples. For a comparison, pass the pre-patch team.py path to each replay and use the original copy for its unit suite. Leave the live routing study closed.

## What the tests establish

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

## Next decision

Keep this version for offline comparison. The independent misses rule out promotion. Treat prior constraints, exceptions and deferred work as separate decisions when assessing any future design. Test whether the response preserves those decisions through a change of destination and whether an unrelated question releases the old topic. Check factual claims even when the question asks only for general advice.

A 99% reduction in real supervision remains unproven. The 24 histories were selected, correlated and reused across drafts. No human correction rate or model improvement follows. Before any live claim, an authorized study needs new independent conversations, a fixed local model and settings, blinded assessment of actual repair turns, and separate checks against trusted records and approval logs. Count wrong targets, omissions, invented actions and unnecessary questions individually. A new study needs its own authorization and budget.
