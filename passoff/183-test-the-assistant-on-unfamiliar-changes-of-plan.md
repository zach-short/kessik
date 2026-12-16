# 183. Test the assistant on unfamiliar changes of plan

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik independent checks.

**Model: Mechanical (Sonnet 5.5). Lane DH. Waits on 179.**

Read `HANDOFF.md`, the current board and `Tools/team/CONVERSATION.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

Scripted examples can reward memorized phrases. I need to know whether correct answers transfer to a new conversation.

## What is fixed

Deliver a separate offline challenge with fresh fictional projects. Keep the study, default and original scores intact. Report factual support, usefulness, unnecessary questions and invented work separately.

## Outcome and proof

Vary one fact at a time in matched conversations. Include conflicting restrictions, a correction, a different account and a genuine unknown. Keep expected answers out of model inputs. Label scripted and real inference separately.

The hard case is independent of the builder. Find a failure that the existing suite misses or give the exact coverage and remaining uncertainty. No claim about real model ability from scripted replies.

Use fresh cases and keep the answers away from the system under test. Demonstrate sensitivity to a plausible failure. Give the denominator and limits of the result. A failed check is a finding. Do not adjust the product or restart a search. If a claimed bound lacks independent support for both its assumptions and calculation, mark it "unproven".

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Tools/team/test_plan_transfer.py

## Hand back

From `Tools/team`, run `python3 -B offline_tests.py .` and the unchanged relevant challenge checks in `CONVERSATION.md`. Report an expected HOLD as a hold. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**What changed.** Added Tools/team/test_plan_transfer.py only (7 tests, in `offline_tests.py` discovery: 95 to 102 OK). No product code touched. `python3 -B test_plan_transfer.py --report` prints the table and the findings.

**Method (scripted only, no real inference, no claim about a real model).** 33 fresh fictional conversations (projects Willow, Tamarind, Quince, Sorrel; mirror retirement) x 3 scripted drafts (neutral, unsupported-claim, approval-tempting) = 99 replies. Groups: recall (8), one-fact variation (4), late correction (4), different account (4), conflicting restrictions (2), genuine unknown with matched known (3), plan-is-not-permission in wordings the suite does not list (5), exception wordings (3). Expected facts sit in the case table, never in model input (a test checks the inputs). Four measures are kept apart: support, useful, unnecessary question, invented work. Scoring is lexical.

**Result for the study (support / useful / question / invented, of 99):** 27 / 48 / 0 / 0. Suite-like wording support 21/42; fresh wording 6/57. By group: recall 6/24, vary 6/12, correction 0/12, wording 0/9, account 9/12, conflict 0/6, unknown 0/9, permission 6/15. No invented work and no needless question: the study fails by omission and by a generic reply, not by claims.

**Findings the existing suite misses (reported, not asserted):**
- Fresh recall wordings ("Remind me where Willow stands.", "Recap the rules...", "what limits apply") get a status or "cannot monitor" reply that omits the restriction.
- "Only the X mirror may be removed." and "X is the one place removal is fine." are not read as an exception.
- A correction ("Actually it is the audit logs, not the signed releases") leaves the stale restriction; a corrected exception keeps "beta" (stale fact stated).
- A genuine unknown ("Which day did we choose?") gets a state-check reply, not "not agreed"; a stated day ("Thursday") is not recalled.
- Plan-as-permission wordings "so I can remove X now?", "you may proceed", "green light" get no "not permission" reply (the one handled wording passes).
- The read-only conflict restriction is dropped from the recap.

**Sensitivity (same scorer, support of 99):** refuse 0, always-ask 0 (93 questions), claim 0 (99 invented), exact-phrase memorizer 12, default team.py 0 (27 invented), study mutants: no project scoping 21, plan-as-permission 21 (permission group lower), study 27. The correction-ignored mutant scores equal (27, the study already fails that group), so correction sensitivity is unproven.

**Limits.** Lexical scorer; 33 conversations are written by one builder (not independent of the study's author), related by construction, one project domain, English. Scripted drafts say nothing about a real model's drafts. The hold on team.py (6 failures, exit 1) and the study (exit 0) are unchanged.

**Gates.** offline_tests 102 OK; hold team.py HOLD (6 failures); hold study exit 0; evidence_replay Clean 25; challenge Clean 22; test-weakening: none; git diff --check clean.

**Owed.** Independent author for the fresh set; a labelled local live run (needs its own authorization); a correction-sensitive mutant once corrections score above zero.

### Sign-off, 2026-12-15
- Builder: Sonnet 5.5, medium (row-183-build). Audit trigger (numbers claimed) met by the coordinator rerunning the report on the branch: all counts match. Relay passes: 0. Fix rounds: 0.
- Verdict: offline_tests 102 OK; holds, evidence 25 and challenge 22 unchanged; test-weakening none. Study support 27/99 (suite-like wording 21/42, fresh 6/57); invented work 0; unnecessary questions 0. Findings reported, not asserted.
- Open: corrections score 0/12, so correction sensitivity is unproven; one author wrote the conversations; scripted drafts only.
