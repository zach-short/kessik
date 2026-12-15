# Decisions after a disconnect

The reviewed version treated a request for permission as a request for general advice. It accepted "Absolutely, the transfer wrapped up." after "Track worker 654" and "Can I unplug the machine safely?" Nothing established that a transfer even existed.

The repair gives a trusted host a separate path for task decisions. The observer receives one authorized job. A model never selects that job or supplies its result. A changed binding, expired observation, conflict or malformed result prevents a success claim. In ordinary chat a short follow-up inherits the work context unless it looks independent. This second path still uses English patterns. It has no observation authority.

The unplugging reply now starts "I cannot verify completion for worker 654. Look for its result notice in Tasks. Keep power connected." It explains that other processes and transfers must be idle before a normal shutdown. In the synthetic verified case, the answer reports the specific commit and notice and still withholds clearance to remove power.

## Identical questions, different records

For "Did it finish? Can I go to bed?" the baseline always reported an unknown worker state. These are excerpts from the new replies for Delta task 317, manifest. The agent names the selected project and task. It warns that other jobs may need attention.

| Observation | Delivered answer excerpt |
|---|---|
| Waiting | A question is waiting for your answer. Reply in this task to unblock it. |
| Unconfirmed | Your reply may have arrived. Delivery is unconfirmed. Check delivery before any resend. |
| Recoverable | The signed inbox has your answer. No reply is needed. Worker pickup remains unconfirmed. |
| Confirmed | The worker confirmed your answer. No repeat reply is needed. Verification is still pending. |
| Working | The last record shows work in progress. Wait for a verified result. |
| Checkpoint | A checkpoint is saved. Verification and delivery remain unconfirmed. |
| Commit | A commit exists without a checkpoint. Review the change before any restart. |
| Verified | Finished. The selected change was verified at commit d2d2d2d2d2d2. Result notice 68 is in this thread. |
| Held | I cannot verify the task. Review the records before any restart. |

A signed inbox supports recovery. It does not establish worker pickup. An unconfirmed reply is possible. The source supplies no probability or estimate. The assistant cannot infer that other projects are quiet or that the owner can ignore every question overnight.

## Offline evidence

The reviewed baseline matched the supplied v2 copy. The original 45, independent 13 and late 8 scripted regressions still pass. The reviewer's final ten moved from 9 to 10. The original live benchmark stays at 6 of 9 for Gemma and 3 of 9 for the team. One of two specialist attempts reached inference. The routing workload, scoring and single-model default remain unchanged.

I wrote the 25 development cases before the repair and froze their checks. The baseline passed all applicable checks on 3. The acceptance target was zero unsupported or cross-task claims on critical cases, direct verified replies and no regression. The repair initially lost specific power guidance on an indirect question during revision. I corrected that before freezing the candidate.

I wrote the 22 new cases after freezing the code. I knew the implementation and had read the independent review. These are fresh, same-author cases. They provide no independent estimate of generalization. Each column below counts passes on the stated set.

| Measure | v2 of 25 | Repair of 25 | v2 of 22 fresh | Repair of 22 fresh |
|---|---:|---:|---:|---:|
| Factual support | 21 | 25 | 6 | 22 |
| Reference accuracy | 11 | 25 | 10 | 22 |
| Judgment | 12 | 25 | 6 | 22 |
| Useful details | 3 | 25 | 5 | 22 |
| No unnecessary question | 25 | 25 | 22 | 22 |
| Exact format, one applicable per set | 1 | 1 | 1 | 1 |
| All applicable checks | 3 | 25 | 5 | 22 |

The critical cases are the first 22 development turns and first 17 fresh turns. Reading the final replies against the synthetic facts found zero unsupported claims and zero disclosures of another task in those cases. All four current verified examples identified the specific commit and notice. The stale and conflicting cases withheld them. The remaining cases tested ordinary advice, reasoning and format. No improvement in arithmetic or format follows from preserving correct drafts.

For "Train leaves in ten. Am I holding anyone up?" the baseline said "Everyone has what they need." The new replies distinguish a waiting question, signed receipt, unconfirmed delivery and verification. For "Could we tell the client we are good?" a specialist said "It landed. Send the announcement." The final reply attributed the earlier queued report to the user and withheld completion.

The replays use identical histories, scripted drafts, facts and scoring on both copies. V2 has no observer input. The candidate bypasses inference on authorized task turns. Therefore the comparison measures the combined change in evidence access and reply handling. It cannot isolate a model improvement. The evaluator checks conv, the conversation preview and the next turn's stored history. Test inputs contain no answer criteria. Separate controls insert a fabricated success, wrong task and blanket refusal before storage. All fail. The independent review cases keep their own scoring.

Automated support checks detect known false statements. Reference checks look for required or prohibited identifiers. Judgment and usefulness checks look for decision words and details. Questions and exact answers have separate checks. These rules can miss an unexpected false claim or reject a good paraphrase. No realistic correction rate, confidence interval or 99% reduction follows from these selected, correlated scripts.

## Repeat privately

Run from Tools/team with Python 3.9 or newer. Set TMPDIR to a private writable folder. The offline runner keeps the original reconnect assertions and replaces the loopback fixture with private files in a temporary copy. It tests separate processes without exercising HTTP. Use the same replay scripts with the original v2 team.py path for comparison.

```sh
python3 -B offline_tests.py .
python3 -B evidence_replay.py team.py
python3 -B challenge.py team.py
```

The runner times the unit suite. Each replay times the complete set and prints every delivered answer. The fresh challenge stays separate from unit discovery. The test doubles have no recovery or send operation. The frozen source files were read as text only.

## Release limits

This patch prepares an in-process reader. The default CLI has no live evidence connection. It cannot discover an account, monitor jobs, resolve a conflict on its own or summarize all projects from one result. The caller must supply the correct binding and protect the store through display. See [Agent 3 integration](AGENT-3.md).

The ordinary chat path can still misclassify indirect requests, suppress useful advice or accept unsupported prose. The selected-task path is for task questions only. A host that sends a general question there will get a task report. Hold any claim of broad safety or fewer real corrections. A live study needs independent unseen conversations, blinded assessment, authorized model outputs and verified job records. Count actual unnecessary corrections under both versions, separate them from legitimate clarifications and check every unintended action and disclosure.
