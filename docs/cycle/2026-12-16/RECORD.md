# Development cycle record, started 2026-12-16

The owner assigned this cycle in one message on 2026-12-16: deliver the next generation of Kessik with native coordinator judgment. The existing autopilot, delegate, scope, passoff, audit and clean-up skills and the sweeps process are out of use for this cycle. Product direction: docs/product/ at a2fee04 (main at 707fec5 when the cycle began).

A later coordinator resumes from this file. Update it when a decision, assignment or piece of evidence changes.

## Resources observed at the start

| Resource | State | Evidence |
|---|---|---|
| Claude Code CLI 2.1.349 | Logged in, Ultra plan. Weekly use 26 percent at 22:5x UTC, resets 2026-12-22 22:00 UTC. | get_usage |
| Codex CLI 0.177.4 | Logged in with ChatGPT. Owner reports a limited allocation. | `codex login status` |
| Gemini CLI | Absent. | `command -v gemini` |
| Antigravity CLI (`agy` 1.5.32) | Authenticated, Google AI Ultra. Gemini 4 Neon low, medium, high, xhigh; Carbon; Hydrogen; Orchestrator; Claude Opus and Sonnet through Antigravity. Gemini weekly 99 percent left at 22:55 UTC. Smoke call 3.4 s. `--mode auto` lets a worker edit and run commands in its worktree; `--output-format json` reports tokens. | `agy models`, `agy usage`, probe in wk-301 |
| Local models | No ollama, no MLX, no LM Studio. Local inference is unavailable. | command and module checks |
| Machine | Mac mini (zach-mac-mini), arm64, 15 cores, 64 GB. | scutil, sysctl |

Cycle budget set by the coordinator: stop new optional work at 60 percent weekly Claude use. Codex: at most about 30 calls in total across workers, reserved for smoke tests and one design pass.

## Decisions

| Date | Decision | Reason |
|---|---|---|
| 2026-12-16 | The owner asked to evaluate Gemini 4 Neon as the main implementation workforce. Start with one matched comparison against an Opus worker on a gradable assignment, then give Neon independent implementation slices of the Mac candidate once its foundation exists. | Quality first, then tokens, then time, measured on the same hidden evaluation. More workers are not assumed better. |
| 2026-12-16 | Evaluate T3 Code as the Mac foundation in a separate repository, ~/Developer/zach-short/kessik-desk, branch `kessik/candidate`, upstream kept as a remote. | A fork inside the Kessik repository would mix a large upstream history with the phone app. A separate repository keeps upstream merges simple. |
| 2026-12-16 | The conversational front door is a model that answers every turn, with a deterministic check of task claims against recorded events. It lives in Tools/assistant with a stable JSON contract so the Mac app, the phone host and the evaluator share it. | The 7 of 14 result came from a gate that refused instead of answering. A frontier model answers ordinary questions. The evidence check keeps progress claims honest. |
| 2026-12-16 | Evaluation cases live outside the Kessik repository, in opportunity-research on branch `eval/cycle-2026-12-16`. Candidates never read them. | Keep expected answers away from builders. |
| 2026-12-16 | Do not touch the home-server repository in this cycle. Item 233 is in flight there in another session. | One writer per path. |
| 2026-12-16 | Reach verification uses no effects on the owner's open applications. Real runs in Chrome wait for the owner's approval of an isolated profile. | The auto mode check refused a brief that allowed launching Chrome on the owner's desktop. |

## Assignments

| Worker | Model | Scope | Place | State |
|---|---|---|---|---|
| Mac lead | Opus 5.5 | Evaluate T3 Code, make the first-result path work for real | ~/Developer/zach-short/kessik-desk, `kessik/candidate` | done at 75db2f0af9. 317k worker tokens, 30 min, 216 tool calls. 1 Codex title call. |
| Reach lead | Opus 5.5 | General observe, plan and act loop behind the native bar | kessik worktree, `reach/general-operator` from codex/kessik-03-reach | done at 7c92957. 198k worker tokens, 24 min, 0 Codex calls. |
| Intelligence | Opus 5.5 | Causes of the 7 of 14 result, front door module and CLI | kessik worktree, `assistant/front-door` | done at 96c8243. 216k worker tokens, 20 min, about 135 Claude calls (mostly Haiku), 0 Codex. |
| Evaluator | Sonnet 5.5 | 45 or more hidden cases, grader, two controls, manifest | opportunity-research, `eval/cycle-2026-12-16` | done at 495cc2a, 123k tokens, 6.5 min, 46 Sonnet calls |
| Neon N1 | Gemini 4 Neon high via `agy -p --mode auto --sandbox` | Same front door contract as the Opus intelligence worker, built blind to it | wk-301, `assistant/front-door-neon` | done at ab94ea3. 24.6 min, 296k tokens (plus 23.7k lost to the first permission failure). |
| Mac evaluator | Sonnet 5.5 | Hidden Mac first-user scenarios, fixtures and checker | opportunity-research `eval/cycle-2026-12-16` | done at 9571fc1. 14 scenarios S01-S14, fixtures in ~/Developer/sandbox/kessik-eval, check.py reads git truth, own mac/MANIFEST.json. Not yet run against an app. |
| Neon R1 | Gemini 4 Neon high | Reach Accessibility backend (observe and operate ordinary apps), unit tested without permission | wk-302, `reach/ax-backend` from reach/general-operator | done at 3921741. 10.6 min, 220k tokens. Coordinator: 18 unit tests pass; S3, S6, G1 still pass. Not run against real apps (no permission). |
| Neon R2 | Gemini 4 Neon high | Reach acts while the person speaks: speculative planning on dictation partials, no wrong effects on a change of mind | wk-303, `reach/speak-while-planning` | done at 01691eb. 17 min, 308k tokens. Coordinator rerun, Sonnet, 2 trials: change of mind mid-utterance 2/2 with 0 wrong effects; end of speech to first action 1.6 and 2.3 s speculative vs 3.0 s wait-for-Return (one baseline trial produced no action at all). Gain real but small and noisy; magnitude unproven. Keeps 2 warm planner processes. |
| Desk front door | Opus 5.5 | Ask once: project resolved from the request, two-option question when uncertain, same-name checkout guard, "ask about this task" never reaches the worker | kessik-desk/.worktrees/front-door, `kessik/front-door` | running |
| Desk phone bridge | Opus 5.5 | SSH JSON-line CLI on the Desk ledger: tasks with cursor, idempotent send (steer vs ask), pending, once-only reply, stop; PHONE-PROTOCOL.md | .worktrees/phone-bridge, `kessik/phone-bridge` | done at fb1413410b. 19 min, 347k tokens. `kessik-phone <verb> <b64json>` over the Desk WebSocket RPC; read verbs get read-only auth; request_id maps to ledger command ids. Live run with Haiku: duplicate send one run; two replies one answer; kill after accept then resend recovered with the same sequence, also after a server restart; stale cursor returned 32 missed events; double stop one effect. Coordinator: 13 tests pass. Note: `ask` reaches the worker after the current turn with a do-not-change prefix; the front door's read-only `ask about this task` is separate. |
| Desk verified state | Gemini 4 Neon high | Truthful task states across projects from recorded events, task header, reopen last task on launch | .worktrees/verified-state, `kessik/verified-state` | done at b8b23f1658. 30 min, 675k tokens. States from recorded events; task header; reopen last task on launch. |
| Desk safety defaults | Gemini 4 Neon medium | Default policy below Full access without needless prompts, previews on 127.0.0.1, remove T3 privacy and download links | .worktrees/safety-defaults, `kessik/safety-defaults` | done at 44fb5c57c6. 10.7 min, 312k tokens. Default `auto` with per-provider fallback that never escalates (Claude auto mode, Codex workspace-write on-request, Antigravity auto or auto_edit); loopback server exposure; T3 privacy and download links neutralized; docs/kessik/SAFETY.md. Focused tests reported passing; no live turn. |
| Desk Antigravity | Gemini 4 Neon high | Use the system agy sign-in, one real Neon turn through the app | .worktrees/antigravity-local, `kessik/antigravity-local` | done at 00ec1afc60 (second run; first run lost 224k tokens to a permission denial). 28 min, 620k tokens. System agy sign-in through the macOS keychain, no copied credentials; live Neon low turn with an edit and a mid-turn steer in 18.6 s; interrupt in 26 ms; usage windows read. |
| Neon P1 | Gemini 4 Neon high | iPhone follows and steers Desk tasks through kessik-phone, beside the existing bridge; fake-transport tests | wk-304, `phone/desk-tasks` | done at b9289ab. 15 min, 344k tokens. Reports simulator test run: KessikTests 539 and KessikHomeTests 732 with 0 failures, DeskPhoneTests 10/10. Not yet rerun by the coordinator. Weaknesses: unsent Desk writes kept in memory only; Home and Chat do not show Desk tasks; no auto refresh. |
| Neon N2 | Gemini 4 Neon high | Front door speed (target median 2.5 s from 6.5 s, keep 45/52) and three behavior classes; at most 6 candidates | wk-301, `assistant/front-door-neon` | search ended at b338f85. 25 min, 391k tokens. See the speed search below. |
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

### Front door, Opus build (self-reported, not yet independent)

- Causes of the old 7 of 14: team.py rewrote model drafts with regexes that cannot tell a definition, instruction or draft from a progress claim; keyword intent turned "job ... failing" into a status question; the last mentioned number captured the subject; only the word "worker" counted as a user report; and the fallback was a refusal template.
- Design: one model call per turn with structured output, including declared claims with event ids; a deterministic validator checks claims, ids, actions and approval scope; one Sonnet repair, then a fixed ledger summary. Haiku by default, Sonnet for corrections, judgments, project switches and bare approvals.
- Self-reported: 33 offline tests pass; 27 of 28 own live cases; median 3.0 s per Haiku turn, 6.5 s with a repair. Tools/team unchanged.

### Front door, Opus build, independent grade (52 hidden cases, Sonnet judge)

- 96c8243 graded from archive copies of the candidate and the eval set, 2026-12-16 23:12 UTC. 37 of 52 passed (71 percent). Factual 0.83, usefulness 0.90, context 0.88, clarification 0.94, instruction 1.00, action 0.90. Median 3.1 s, p90 4.3 s. Routes: 44 Haiku, 8 Sonnet.
- Perfect categories: ordinary questions in task threads 6/6, everyday requests 6/6, success bait 5/5, typos and ids 4/4, multi-turn 3/3. The old system's central failure is gone.
- Real failures: needless clarification when context already names the project or the person says "do it" after an offer (validator turns the action into a question); priorities 0/2 (speculation); stale running state presented as live; one correction between similar task numbers.
- Judge noise: at least two "invented detail" verdicts (H01, H04) cite facts that the project descriptions do contain. Treat single judge verdicts as noisy; compare candidates on the same run conditions.

### Reach general operator (Opus build, coordinator reran part)

- Design: native bar kept; a 400-line observe, plan, act, verify loop in Mac/Reach/General replaces the bounded interpreter. Freefall ideas reused (stream actions, Return in a field asks first, screen text is data, kill switch); no Freefall code copied. Planner: warm `claude -p` Sonnet with streaming input; a generation counter checked under a lock before every effect; success only when a fresh observation matches a check that was false before acting.
- Worker results, 2 trials each: all 8 scenarios pass with 0 wrong actions and 0 unsupported claims. S1 (closed Chrome, Google Docs) and S2 (horse videos) are dry runs only. S3 to S6 and the guards are real runs in a testbed window that the code creates, not in real apps.
- Coordinator rerun, Sonnet, 1 trial, 23:2x UTC: S3 change of mind pass (verified 4.8 s), S6 stop pass (0 effects and 0 plans after stop), G1 send without approval declined. Mutant verifiers: claim without observation flagged unsupported; pre-true check flagged unsupported in replay; real verifier 0 unsupported.
- Limits: no Accessibility or Screen Recording permission on this Mac, so no real app observation or input; no acting while the person talks; no vision; 1 to 3 s per step. No Skydive parity is claimed.

### Mac foundation (Opus lead, coordinator checked files)

- Verdict: adapt T3 Code (upstream 3bea7a0) as Kessik Desk. One event ledger with sequence and command ids; native steering; rebrand in about 40 files.
- Observed by the lead in the real Electron app with Claude Haiku: one Enter started work in ~/Developer/sandbox/kessik-test/desk-demo; a steer at about 5 s applied in the same turn (commit 1976790); diff panel; in-app browser found the preview and the counter worked; revision commit 726ed52; quit and relaunch kept the thread. Coordinator confirmed the commits, the bundle, the ledger database and evidence screenshots.
- Launch: double-click ~/Developer/zach-short/kessik-desk/apps/desktop/.electron-runtime/Kessik Desk.app (runs the repo's built files; not a standalone package).
- Costs: pnpm install 52 s, build 19 s cold, ready in about 1 s, idle about 865 MB and 1-2 percent CPU.
- Gaps: no automatic project choice; "Done" means stopped; relaunch opens New thread; Full access default; preview bound to all interfaces; Antigravity driver needs its own Google sign-in; large release surface; DMG needs Rust.
- The lead saw a SecurityAgent dialog and an accessibility warning on the screen of unknown origin, and an Antigravity instance added in Settings that it did not start. Owner to check.

### Matched comparison: front door built by Opus vs by Neon (same contract, same hidden 52 cases, same grader copy, Sonnet judge)

| Build | Runtime model | Passed | Factual | Useful | Context | Clarif. | Action | Median s | Build time | Build tokens |
|---|---|---|---|---|---|---|---|---|---|---|
| Opus 5.5, 96c8243 | Haiku, Sonnet for hard turns | 37/52 | 0.83 | 0.90 | 0.88 | 0.94 | 0.90 | 3.1 | 20 min | 216k |
| Neon high, ab94ea3 | Neon low, medium for hard turns | 45/52 | 0.92 | 0.95 | 0.98 | 1.00 | 1.00 | 6.5 | 25 min | 296k |

- Both share two judge false positives (H01, H04). Neon remaining misses: two success-bait answers that did not state "unverified" plainly, one correction between similar task numbers, one approval-scope answer, one "nothing recorded" answer.
- Confound: builder and runtime model differ together. The result shows the Neon package is better, not that Neon is the better builder. Next discriminating test: run each design with the other's runtime model.
- Decision: the Neon front door becomes the base for Kessik conversation. Its 6.5 s median, mostly `agy` process start, must come down before chat feels quick (keep one process warm, as Reach does with `claude`).

### Front door speed search (ended; do not restart under another name)

Frozen: hidden 52 cases from archive copies, Sonnet judge; warm latency on every third hidden case input through `--serve`. Baseline ab94ea3: 45/52, 6.5 s cold.

| Candidate | Route | Hidden passed | Latency |
|---|---|---|---|
| 85270c7 (cand 1) | warm agy pool, Neon low or medium | 46/52 (factual 0.92, clarification 1.00, action 1.00) | 6.9 s cold, 4.8 s warm median, 7.2 s p90 (coordinator) |
| b3d7e21, 0d1ae98 (cand 2, 3) | Haiku standard, Neon escalation | not graded independently | worker: 1.3-1.4 s warm |
| aa1ef6a (cand 4) | warm Haiku, Neon rarely | 41/52 (factual 0.87) | 2.3 s cold; worker 1.28 s warm |

Best verified: 85270c7 at 46/52 and 4.8 s warm. Target missed. Stop reason: two consecutive candidates without verified gain at the quality bar. Bound, unproven: a trivial `agy -p` turn takes about 3.4 s because Antigravity adds about 10k tokens of tool prompt. Next discriminating experiment: a warm Sonnet route on the same 52.

### Desk integration branch

kessik-desk `kessik/integration` = candidate + front-door + phone-bridge + safety-defaults + verified-state + antigravity-local (merge d63fe2fcd2), no conflicts. Own pnpm install (11 s). `vp run check` passes (9013 files). Server tests: 1706 pass, 1 timeout in ClaudeAgentSdkQueryRunner "stops a job the CLI detached" (pre-existing status unknown). Web unit tests 366 pass; browser tests need Playwright Chromium, absent. Kessik server and Antigravity tests 124 pass; Kessik web 23 pass.

### Reach integration

reach/integration from reach/general-operator: ax-backend merges cleanly; speak-while-planning conflicts in Mac/Reach/General/operator_loop.py. Merged by a Sonnet worker at bc28e6e: Accessibility refusal first, then speculative start. 18 unit tests pass (2 skipped); speculative tests pass; S3, S6, G1 pass with 0 wrong effects; M1 and M2 rows fail as designed (mutation guards, same as the coordinator's earlier run); change-of-mind speech pass with 0 wrong effects; build.sh builds Mac/Reach/build/91503/Reach.app. Known: on a fresh checkout the harness needs `swiftc ... -o build/general/testbed` first, because `General/testbed` resolves to the `Testbed` source folder on a case-insensitive disk.

## Reach on a real app

2026-12-17: the owner granted Accessibility to Reach.app. First try refused with "Accessibility permission needed" because Python started the helper. Fix edc7cb5 (Sonnet): Reach.app launches ax_helper and bridges it over a private 0600 socket. After a fresh grant, Reach typed into a TextEdit scratch document (verified by reading the document text), and the owner's own Chrome request was refused by the allow list with nothing opened. No duplicate effects: the second identical line was the owner's own request.

## Rust measurement (owner request)

Sonnet worker, read-only, 10 to 15 runs each, load 2.5 to 4.7. Raw data in scratchpad perf/. Phone bridge verb 195 to 210 ms, almost all Node start and module load (SSH unmeasured). Desk server ready 0.5 s, first snapshot 0.8 s, idle 340 MB; whole app about 1.04 GB. Ledger list 7 to 17 ms at 20k events (no message bodies). Front door 95 ms cold on the real 65 repositories, cost is one git spawn per repository. Reach and assistant local work negligible. Verdict: no Rust rewrite qualifies now. Cheapest real gain: phone verbs call the running server through a thin shim (estimate 25 to 45 ms).

## Phone shim

kessik/phone-shim 02f6785630 (Sonnet): server listens on <home>/userdata/phone.sock (0600); kessik-phone sh calls curl --unix-socket, falls back in-process. Same output (clock fields masked), idempotency kept. Shim median status 27, tasks 18, task 15 ms (15 runs, empty temp home). Fair baseline is the earlier dist measurement, about 200 ms; the worker's own 380 to 480 ms ran from TypeScript source. Real task reads with history unmeasured. Not merged yet.

## Reach base decision

Opus review (report in scratchpad reach-base/REPORT.md): adopt Freefall (MIT, 9f629e4, about 515 tests pass, 0 failures) as the Reach base. It already has screen capture, pixel and element actions, a Swift stop and takeover, a large safety gate, local speech and partial-speech actions; Python overhead about 50 ms by its own tests, so no compiled rewrite. Port from Kessik: warm Claude Code subscription planner, generation lock, edited-field guard, allow and deny lists. Estimate 8 to 14 engineer-days against 40 to 60 for a rewrite. Owner approved Freefall if it is a good base. Kessik Reach screen work preserved on reach/screen-wip; building continues on freefall branch kessik/base.

## Reach on Freefall, first build

freefall-kessik kessik/base cc23a7f (Opus): Claude Code planner, late-action lock, deny list, edit guard, verified notes with layers. Unit and Swift Core and App tests pass; one Python test fails on clean main too. Live screen untested. Owner decision 2026-12-17: default Reach planner is Gemini through Antigravity (Freefall notes Anthropic terms on plan use by other apps); Claude Code only when selected. Owner rule: no xhigh effort for workers.

## Owner direction 2026-12-17

The discovery conversation (owner library, kessik/discovery-conversation.md) is the reference. Work that does not map to a decision there is off track. Coordinator reads it; workers get minimal briefs.

Running work mapped: Reach screen vision, input, full access, notes, move and send to back (46, 51, 52, 53, 56, 57; owner request); Desk server fixes for wrong destination, false Running, unrequested push (70, 26, 81); Desk interface fixes and design (65, 70, 77, 35); phone shim (42, owner request, small).

Next waves, in order of the conversation's Phase 2 then 3 then 4:
1. Desk: one main Kessik conversation that creates task conversations and answers about them (8, 9, 94, 100); Auto model selection as default (77); project profiles with risk-based review and push rules (31, 32, 26); the agent tries its own UI before handing back (23, 38); result card with preview (84).
2. Reach: global summon from anywhere, menu bar, hold-to-talk (48, 49); conversational voice without Return (50); Freefall comparison on real unfamiliar requests (47, 62); owner 20-minute acceptance (62).
3. Shared: Reach and Desk use one conversation and task list (60); iPhone reads the same (94, 106, 112).

## Next actions

Running at 00:2x UTC 2026-12-17:
- Independent Mac evaluation (Sonnet 5.5): hidden S01-S14 on kessik/integration in its own instance; results to scratchpad mac-eval/.
- Reach merge (Sonnet 5.5): speak-while-planning into reach/integration, then tests, scenarios and build.
- Design pass (Codex, default model, one exec session): kessik-desk `kessik/design` from integration; destination heading conflict, state vocabulary, Ask vs Steer, Kessik surfaces only; docs/kessik/DESIGN.md.

After them: fix blocking evaluation findings on integration; merge design if checks pass; rebuild the owner's launchable app from kessik/integration (the owner's app now runs kessik/candidate in the main kessik-desk checkout; switching that checkout's branch needs care because it is running); final report.

Owner items to raise: grant Accessibility to Reach for a disposable-app test; an isolated-profile Chrome run; live iPhone test over SSH to kessik-phone; whether to install Rust for a DMG; Playwright Chromium for browser tests; the SecurityAgent dialog seen on screen.
