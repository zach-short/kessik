# Development cycle record, started 2026-12-16

The owner assigned this cycle in one message on 2026-12-16: deliver the next generation of Kessik with native coordinator judgment. The existing autopilot, delegate, scope, passoff, audit and clean-up skills and the sweeps process are out of use for this cycle. Product direction: docs/product/ at a2fee04 (main at 707fec5 when the cycle began).

A later coordinator resumes from this file. Update it when a decision, assignment or piece of evidence changes.

## Resources observed at the start

| Resource | State | Evidence |
|---|---|---|
| Claude Code CLI 2.1.349 | Logged in, Ultra plan. Weekly use 26 percent at 22:5x UTC, resets 2026-12-22 22:00 UTC. | get_usage |
| Codex CLI 0.177.4 | Logged in with ChatGPT. Owner reports a limited allocation. | `codex login status` |
| Gemini CLI | Absent. Gemini is unavailable for this cycle unless the owner installs it. | `command -v gemini` |
| Local models | No ollama, no MLX, no LM Studio. Local inference is unavailable. | command and module checks |
| Machine | MacBook, arm64, 15 cores, 64 GB. | sysctl |

Cycle budget set by the coordinator: stop new optional work at 60 percent weekly Claude use. Codex: at most about 30 calls in total across workers, reserved for smoke tests and one design pass.

## Decisions

| Date | Decision | Reason |
|---|---|---|
| 2026-12-16 | Evaluate T3 Code as the Mac foundation in a separate repository, ~/Developer/zach-short/kessik-desk, branch `kessik/candidate`, upstream kept as a remote. | A fork inside the Kessik repository would mix a large upstream history with the phone app. A separate repository keeps upstream merges simple. |
| 2026-12-16 | The conversational front door is a model that answers every turn, with a deterministic check of task claims against recorded events. It lives in Tools/assistant with a stable JSON contract so the Mac app, the phone host and the evaluator share it. | The 7 of 14 result came from a gate that refused instead of answering. A frontier model answers ordinary questions. The evidence check keeps progress claims honest. |
| 2026-12-16 | Evaluation cases live outside the Kessik repository, in opportunity-research on branch `eval/cycle-2026-12-16`. Candidates never read them. | Keep expected answers away from builders. |
| 2026-12-16 | Do not touch the home-server repository in this cycle. Item 233 is in flight there in another session. | One writer per path. |
| 2026-12-16 | Reach verification uses no effects on the owner's open applications. Real runs in Chrome wait for the owner's approval of an isolated profile. | The auto mode check refused a brief that allowed launching Chrome on the owner's desktop. |

## Assignments

| Worker | Model | Scope | Place | State |
|---|---|---|---|---|
| Mac lead | Opus 5.5 | Evaluate T3 Code, make the first-result path work for real | ~/Developer/zach-short/kessik-desk, `kessik/candidate` | running |
| Reach lead | Opus 5.5 | General observe, plan and act loop behind the native bar | kessik worktree, `reach/general-operator` from codex/kessik-03-reach | running |
| Intelligence | Opus 5.5 | Causes of the 7 of 14 result, front door module and CLI | kessik worktree, `assistant/front-door` | running |
| Evaluator | Sonnet 5.5 | 45 or more hidden cases, grader, two controls, manifest | opportunity-research, `eval/cycle-2026-12-16` | done at 495cc2a, 123k tokens, 6.5 min, 46 Sonnet calls |
| Survey | Sonnet 5.5, read only | Older Mac branches, wk/915xx, home host bridge, phone protocol | read only | done, 120k tokens, 85 s |

## Preserved work in progress, not to be modified

- ~/.codex/worktrees/kessik-01-mac/kessik: uncommitted Mac/chat_runner.py.
- ~/.codex/worktrees/kessik-03-reach/kessik: uncommitted Reach README, build.sh and signing.sh.
- ~/Developer/zach-short/opportunity-research: unrelated untracked files on main.

## Evidence

### Survey of older work (Sonnet 5.5, read only)

- Carry from codex/kessik-01-mac (6e66334): checkout fingerprint (real path, device, inode, HEAD text) as a stale-checkout guard; write-once process receipts; the rule that an exit code is "returned, unverified"; never drop unsent local edits. Leave the Terminal handoff and the query-plan trial. codex/mac-workflows is an ancestor with nothing unique.
- wk/91502 is a Reach challenge evaluator; wk/91504 the phone Home briefing; wk/91505 independent review reports of the old Mac client; wk/91506 a comment removal sweep. None blocks this cycle.
- Home host: the phone reaches the mini only through SSH forced commands (`bridge <verb> <base64url json>`, one JSON line back). No listener, no push; the phone polls. Provider-neutral and worth keeping: signature.py, admission limits, request_id receipts, once-only pending and reply decisions, results from git facts. Claude-specific: start.py flags, ask and stop hooks, pane typing replies. Codex appears nowhere in the bridge.
- Minimum for the phone to attach to a Mac-hosted ledger: projects, stable task ids, idempotent send with request_id, task state with result facts and read age, pending questions, once-only reply, stop, and a monotonically increasing event cursor.

### Hidden conversation evaluation (Sonnet 5.5)

- 52 cases in 13 categories at opportunity-research `eval/cycle-2026-12-16` 495cc2a. Manifest sha256 a630a6f0...8ce5. The coordinator verified the manifest from a separate archive copy (exit 0).
- Controls, 15 judged cases: reference 14/15 passed, trusting control 0/15 (factual 0.00), cautious control 3/15 (usefulness 0.34). The grader rejects both blunt failures.
- Known weakness: expectations sit beside the cases. Grade only from an archive copy in a scratch folder so a candidate cannot find them by path. Regex checks are brittle; the judge carries usefulness.

## Next actions

Read each worker result, verify its central claim directly, then assign the next most valuable piece.
