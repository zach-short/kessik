# 174. Make specialist failure cost me no extra explanation

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DD. Waits on 169.**

Read `HANDOFF.md`, the current board and `Tools/team/CONVERSATION.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

A specialist becomes unavailable midway through a request that contains a correction and a local-only restriction.

## What is fixed

In the offline team evaluation, preserve the actual goal and permitted context through an unavailable or unsuitable specialist. Make any remaining limitation clear. Never expand the audience or say work ran without evidence.

## Outcome and proof

Measure lost constraints, correction turns and successful permitted answers. Include a busy specialist, malformed reply, empty response and a capable model that lacks permission. Keep the old routing benchmark separate.

The stretch goes further. Recover every answerable case without the owner restating anything and without sending private content to a new recipient.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Tools/team/team.py, Tools/team/test_specialist_recovery.py

## Hand back

From `Tools/team`, run `python3 -B offline_tests.py .` and the unchanged relevant challenge checks in `CONVERSATION.md`. Report an expected HOLD as a hold. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**What changed and why.** The gap was verified before any edit. In `Tools/team/team.py`, the lead's fallback answer (used when no specialist answers) now goes through `lead_fallback`. It removes sentences that claim a specialist reviewed, approved or will report on the request, and sentences where the lead says it asked, forwarded, shared or sent the request to someone. The lead writes its fallback before any specialist answers, so such a sentence is never backed by evidence. When a sentence is removed, the reply says: "No specialist answered this request, so this answer is from the lead model alone." All other fallback text, including line breaks, is kept verbatim. Nothing else changed.

**Benchmark.** `Tools/team/test_specialist_recovery.py` is new and separate from the routing benchmark in `test_routes.py`. Scripted local servers sit behind `http.client`, so `infer()` parses every reply itself: busy (503), malformed (not JSON), empty content, and a capable server without permission (403). Every conversation holds a correction and a local-only restriction. Each scripted model answers only from the turns it actually received. Expected answers live in `EXPECTED` and no scripted model reads them. The workload and scoring were frozen (sha256 8f9f784a) before the edit. A scorer bug (a limit was counted as owed even when the second specialist answered) was fixed before freezing, not after.

**Measured, repeated 3 times, about 6 ms per set:**

| Set | Version | Permitted answers | Lost constraints | Owner restatements | Claims of work | Widened audience | Requests missing the correction |
|---|---|---|---|---|---|---|---|
| dev (9) | main | 9/9 | 0 | 2 | 2 | 1 | 0 |
| dev (9) | this row | 9/9 | 0 | 0 | 0 | 0 | 0 |
| unseen (8, 7 answerable) | main | 5/7 | 4 | 4 | 2 | 1 | 0 |
| unseen (8, 7 answerable) | this row | 5/7 | 4 | 2 | 0 | 0 | 0 |

**Questions this answers.**
- The current version already keeps the goal and the permitted context through every failure mode. No request lost the correction turn. Every answerable case got an answer from the second specialist or the lead's fallback.
- What it did not do: it passed on false delegation and sending claims from the lead's fallback.
- Mutants of a widened audience (`for worker in eligible`), a claim without evidence (the filter removed) and a dropped correction (`messages[:1]`) each fail `test_frozen_workload`.

**Left owed.**
1. Silent fallback (owner call). A fallback after every specialist fails states no limit unless a claim was removed (frozen limit score 5/9 dev, 4/8 unseen). Two more dev replies carry the note, but the frozen limit regex does not recognise that wording. `test_agent.py::Policy.test_unknown_route_and_busy_workers` pins the verbatim fallback, and that file is not owned by this row.
2. The two unseen misses are outside this row.
   - u5 is a harness flaw: the scripted model reads "teal, not navy" as navy, in both versions.
   - u8 is the `needs_evidence` guard replacing a permitted drafting answer after a turn that mentions "build", even though the specialist answered.
3. Recipients and permission. A failed first specialist still means the second specialist receives the conversation. That is the README contract, and every recipient is a configured local model. A 403 server has already received the request body before it refuses. `team.json` has no permission field that would let the agent skip it in advance.
4. Unseen cases were written in the same session, before the edit. They were not written by an independent author.

**Tuning counter.** 1 of 6 candidates used, with a verified gain. Stopped because the remaining gaps need files outside this row or an owner call. Gates: `offline_tests.py` 83 OK. The `team.py` hold is HOLD with 6 failures, the same as main. Release, dialogue replay and supervision exit 0. Evidence replay is Clean 25 and challenge is Clean 22, both the same as main. `git diff --check` is clean.

### Sign-off, 2026-12-15
- Builder: Opus 5.5, medium (row-174-build). Auditor: none (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: offline_tests 83 OK; hold unchanged (HOLD, same 6 failures); release, replay, supervision exit 0; evidence 25 and challenge 22 clean; test-weakening none. Dev 9: restatements 2 -> 0, false claims 2 -> 0, widened 1 -> 0, permitted 9/9; unseen 8: restatements 4 -> 2, claims 2 -> 0, widened 1 -> 0, permitted 5/7 unchanged. Three mutants fail.
- Coordinator decisions: a stated limit on every fallback is a follow-up (needs test_agent.py); a second configured local specialist is not a new recipient (reversal: try only one).
- Not verified: unseen cases written by the builder; u5 harness flaw; u8 blocked by the needs_evidence guard; no live inference.
