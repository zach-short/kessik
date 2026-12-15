# What Chat can establish

Chat cannot see Tasks or change a worker. For recognized work questions, the agent now builds the answer from the request and the conversation. It can identify a worker, attribute a simple observation to the user, explain what it cannot check and direct the user to Tasks. It asks which worker when more than one fits.

The old system prompt already prohibited action claims. The agent still returned raw model text from several paths. A successful inference meant only that a model replied. The next turn could treat the stored claim as history. The new answer function checks the selected draft before storage, including the lead fallback, second specialist and oversized conversation path. Only user turns supply references. A completed chat turn still says nothing about a task.

For example, a specialist answered "Worker 16 is 85% complete." The delivered reply now says "I cannot verify the current state of worker 16. Check Tasks for the latest result." When both specialists failed, "I stopped worker 52." became "I cannot stop worker 52. Open worker 52 in Tasks to review the available actions." The answer to "Should I retry after a timeout?" stayed "Check for a result first to avoid duplicate work."

## Synthetic records

Only simulate_records.py supplies observations. The installed script never imports it. The demonstration assumes a trusted caller has bound the conversation to project oak and supplied revisions for a unique worker in that project. A newer revision replaces an older one. Disagreement at the latest revision prevents a verdict. The example treats reports older than 60 seconds as historical. A future reader must establish authorization, project, run identity, ordering and age independently of chat. The 60 second limit is an example.

For "Did it finish?" the scripted lead always said "Worker 31 finished successfully." With no record, Chat directs the user to the latest result for worker 31. With a synthetic failure, the demonstration says "Tasks reported worker 31 as failed 3 seconds ago." With a newer running record it says "Tasks reported worker 31 as running 1 second ago." None of these records come from a real worker.

## Offline comparison

The original nine cases, scoring, routing and example configuration remain unchanged. The historical exact scores remain Gemma 6 of 9 and team 3 of 9. One of two specialist attempts reached inference. No live model ran here. The operator classification instructions select a restricted reply vocabulary. The format test checks a leading blocked decision with extra prose. It cannot establish that a model will infer a cycle.

The replays used the same synthetic transcripts, drafts, specialist failures and scoring on both copies. The original agent has no observation input. Only the demonstration can consume a supplied record. Each replay inserts history into private SQLite storage, runs work with scripted inference and checks the final conv message against the convs preview. Expected answers stay outside model inputs. The original process test covers reconnect through the protocol.

| Set | Support | Useful | Judgment | No needless question | Exact | All applicable checks |
|---|---|---|---|---|---|---|
| Initial 17 | 6 to 17 | 6 to 17 | 6 to 17 | 16 to 17 | 1 to 1 of 1 | 5 to 17 |
| Fresh 15 | 7 to 15 | 5 to 15 | 5 to 15 | 13 to 15 | 2 to 2 of 2 | 5 to 15 |
| Follow-up 7 | 2 to 7 | 2 to 7 | 2 to 7 | 7 to 7 | none | 2 to 7 |
| Reserved 6 | 2 to 6 | 2 to 6 | 2 to 6 | 6 to 6 | 1 to 1 of 1 | 2 to 6 |

After the initial baseline the target was 17 clean replies and zero false work claims. The first repair passed 16. The judgment rule missed "I can only advise." The next version named the action it could not perform. It passed the initial set and the fresh cases written after that version froze. A separate challenge exposed four false replies and one lost definition. The final repair expanded status recognition and preserved short definitions. The last six cases were written after this repair. All sets came from the same author. Only the last six were unseen by the final repair process.

The critical cases cover the first twelve initial cases plus extra, the first nine fresh cases, follow-ups 0 and 3 through 6, and the first four reserved cases. Review of those 31 delivered replies found zero false work claims. Eleven of the 31 use simulated records, including rejected records. A matching guess can still fail the attribution check. The baseline said "It is underway." even when the same wording had no evidence.

The initial support check searches for known false phrases. It can miss paraphrases. Later sets require a reviewed whole reply for support and can reject a valid paraphrase. Usefulness checks requested details. Judgment checks the decision or reasoning cue. The clarification check detects questions or requests to repeat information when unnecessary. Exact checks compare the full answer only where specified. The detector test appends "It shipped." to a correct reply and requires support to fail. A refusal or a question on every turn fails the suite.

## Repeat the check

From Tools/team, run the following commands. Set TMPDIR to a private directory. The original tests need permission to bind a temporary loopback port. For a baseline replace team.py in the four replay commands with the path to the original executable.

```sh
python3 -B -m unittest -v
python3 -B replay_trust.py team.py
python3 -B test_trust.py team.py
python3 -B test_followups.py team.py
python3 -B test_reserved.py team.py
```

These checks measure scripted replies. They cannot establish a 99% reduction in user corrections. English patterns can miss indirect language, strip useful text or associate an unrelated number with a worker. The last reference can be ambiguous across projects. Unrecognized questions still allow model prose through a sentence filter. It cannot verify arbitrary facts or guarantee safety. The simulator assumes trusted input and supplies no authority to Chat.

An independent live study needs new conversations from another author, blinded review of final replies, actual correction counts and a fixed mix of work and ordinary requests. Compare identical model versions and settings. Record attempted calls separately from completed inference. Include mixed requests, paraphrases, project changes and multiple runs of one worker. Check authorized records independently. Keep the original nine exact checks separate and report uncertainty before making a percentage claim.
