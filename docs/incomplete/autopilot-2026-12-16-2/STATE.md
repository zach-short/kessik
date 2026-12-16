# Autopilot run 2026-12-16, second run

## Run

- Start: 2026-12-16 15:50 EST. Sentinel: "kessik-autopilot-2026-12-16-wren".
- Predecessor: docs/incomplete/autopilot-2026-12-16 (closed 09:34 EST; RUNDOWN.md there).
- Coordinator: Opus 5.5, primary checkout. Builder rules: docs/incomplete/autopilot-2026-12-16/builder-rules.md.

## Request (owner, 2026-12-16 about 15:45 EST)

Decisions on the predecessor's list, then: "Continue prioritizing the complete phone-to-agent experience. Minimize unnecessary user intervention without compromising authorization or correctness." Exclusions carried over: Mac/, active reservations, deployment and release; keep approvals, mandatory reviews and holds; the performance recorder untouched; home-server is never pushed.

## Owner decisions (2026-12-16 about 15:45 EST)

1. Row 12: the task line in the chat, details in Tasks. Preserve the Quiet design direction.
2. Row 13: tap-only Answer for now. Later: subtle, expandable automatic answer records, only after sufficient independent evidence of reliability.
3. Effort: do not hardcode High. Default Medium until adaptive effort selection exists. Allow Low for simple work and High for difficult work. Preserve explicit user overrides.
4. Authentication: reuse the existing authentication for routine approvals; fresh authentication for sensitive actions; preferences configurable.
5. Matcher: keep primary. Evaluate router against it in shadow mode on identical real requests: correctness first, then resource use, then response time. Do not turn on automatic answers.
6. Home-server 232 approved, including the push of the verified deny rules to claude-home main after the required testing and independent review.
- Planted-git findings stay blocking. Resolve row 196's display ambiguity before signed phone approvals are enabled. Bridge starts stay off by default until the installation and live test succeed. Keep the drawer branch (wip-drawer-no-more-fold) for a separate review.

## Caps

- End: 2026-12-16 23:50 EST (eight hours, default).
- Usage: weekly 18% at start; stop launches at 43% (25 points).
- Agents: 6 active, at most 4 builders (default; the predecessor's raise to 5 was for that run).
- Fix rounds per row: 2. Row 196 gets a new round by the owner's explicit decision ("Resolve row 196's remaining display ambiguity").

## Queue

| Row | Builder | Review | Waits on | Status |
|---|---|---|---|---|
| 196 B2 | Opus 5.5 medium | fresh Deep (Fable 5.2 high) | none | launch |
| 199 effort | Opus 5.5 medium | builder evidence plus coordinator check | none | launch |
| hs232 | Sonnet 5.5 medium | Deep (Fable 5.2 high), then push claude-home | none | launch |
| 197 fresh authentication | Opus 5.5 medium | Deep (Fable 5.2 high) | 196, 199 (files) | queued |
| 198 results and Close in Tasks (row 12 child) | Opus 5.5 medium | independent | 196, 197 (BridgeLink) | queued |
| hs233 router vs primary in shadow | Opus 5.5 medium | Deep | hs232 (bridge_selftest) | queued |

## Agents

| Agent | Role | Model, effort | Launched | Lane |
|---|---|---|---|---|
| builder 196 fix 3 | row-196-fix3 (merges row-196-build) | Opus 5.5, medium | 15:51 | sim 1 |
| builder 199 | row-199-build | Opus 5.5, medium | 15:51 | sim 2 |
| builder hs232 | home-server-row-232-build and claude-home-row-232-build | Sonnet 5.5, medium | 15:51 | none |

Board: Kessik b9a3bca (items 197-199 added; 196 and 199 claimed; 196 narrowed to QuestionCardView, ChatView, BridgeLink, TaskLine, BridgeTests so 199 can hold AssistantModels). Home-server 3b78cc3 (232 approved and claimed; 233 added), local.

## Returns

- 16:14 EST, hs232 builder stopped before any edit: start.JOB_DENY pins the deny list, so claude-home alone would break every start. Gave bridge/start.py (JOB_DENY only), board ca15dbe. Ordering: claude-home push only after the owner installs the new bridge.
- 16:14 EST, builder 196 fix 3 (Opus 5.5 medium): 095f5e4, item c82c13a. Every space drawn as a dimmed middle dot; Core Text: B2 inputs identical at 0 of 115 pairs (115 of 115 with plain spaces); 703 tests. Fresh Deep review (Fable 5.2 high) launched.
- 16:14 EST, builder 199 (Opus 5.5 medium): Medium default, job's own level kept, signed; control first unmounted (job card is HandoffCardView.swift), files extended 4331024, mounted; coordinator saw "Opus · Default" beside Medium: it was the tier, now "Default tier". 697 tests; byte match with start.py; mutants; screenshots. test-weakening none. Landed 17ef511, pushed.

- 16:16 EST, fresh Deep review 196 (Fable 5.2 high) at c82c13a: B2 closed through SwiftUI Text; dot readable; replay 13/13. BLOCKING B3: SwiftUI Text hyphenates inside a word, drawing a "-" that is not in the input (representative vs representa-tive gave identical full-screen PNGs). Non-blocking: N1 use ␣, N2 tool name unchecked, N3 Read again keeps typed text. Fix round 4 (owner decision) sent: rows the card controls, one-line Text per row, tests that render the card's own view.

- 16:37 EST, builder hs232 (Sonnet 5.5 medium): home-server 5af6031, claude-home 1e79484 (one line). 4 gates PASS. Deep review (Fable 5.2 high): rules, pin and claude-home line clean; sandbox layer established by two live haiku runs; ordering confirmed both ways (push claude-home only after the owner's make bridge-install). BLOCKING B1: close guard with since=0 refuses ordinary repos (5 of 26 real repos by file size; config-shaped files; committed gitlinks) and names no file. Fix round 1 sent: bound by the run/job-N file time, name up to 3 findings, N1 start message says what to do, N2 vacuous fsmonitor test, N3 skip guard after an earlier refusal.
- 16:37 EST, builder 196 fix round 4: eb9d7d3, item 077bc9b. PermissionRowsView (rows by character count, one-line Text per row, sideways scroll), space mark ␣, ASCII rule on the tool name, Read again clears text. Render tests through the card's own view; mutant 264 failures; 706 tests. Sent to the same fresh Fable reviewer for verification.

- 16:58 EST, hs232 fix round 1: 391112d (bound by run/job-N/settings.json mtime; findings named; N1-N3). Earlier reviewer not resumable (worktree gone); fresh Fable 5.2 high verifier launched, asked first whether the guard trusts a job-controlled file time (mtime can be backdated; ctime cannot).
- 16:58 EST, Fable verification of 196 round 4 (077bc9b): NON-BLOCKING. B3 closed (0/40 full screens en_US and de_DE; 0/1604 rows view; no overflow in 24; replay 13/13; 706 tests). N1 hidden scroll indicator, N2 tool-name rule one layer, N3 empty tool name, N4 untested Read again. Builder not resumable (worktree gone); fresh Opus 5.5 medium builder launched on row-196-final for the polish and sign-off. 196 holds AssistantModels again (b241616).

- 17:10 EST, builder 196 polish (Opus 5.5 medium, row-196-final): 3029ac4 (N1-N4, two-layer tool rule), sign-off 94b670b, merge of main e835882 (STATE only). 722 tests 0 failures; 4 mutants. test-weakening: the reviewed fixture-writer skip only. Landed e835882, pushed. Claimed 197.
- 17:10 EST, hs232 verifier (Fable 5.2 high) stopped by API safeguards ([cyber]) on a brief that asked for a backdating probe. One relaunch with a defensive read-only brief. If stopped again: HOLD hs232 for the owner.

- 17:14 EST, hs232 verification (Fable 5.2 high, defensive brief; ran to the end): BLOCKING B1 gitlink freshness read from job-written .git/index times (and a split index hides entries); B2 nested .git skipped when not fresh (a pre-bound tree renamed in). Clean: file checks use max(ctime, mtime), bound in the 0700 state folder, furlough and usdeed-notes clones close, bridge 1366 ok, bound-0 mutant. Fix round 2 of 2 (last) sent: gitlinks against the base tree, split index stops, any nested .git is a finding, no job text in the reason. If a blocker remains after round 2: HOLD.
- 17:14 EST, builder 197 launched (Opus 5.5 medium, lane 1).

- 17:41 EST, builder 197 (Opus 5.5 medium): ce056f3; 738 tests; 5 mutants; test-weakening none. Deep review (Fable 5.2 high): BLOCKING B1 lowering the setting accepts the passcode (deviceOwnerAuthentication), B2 the call site in `signed` and the picker's check are untested (two planted mutants passed 738 tests). Verified: one path to the key, fresh prompt is fresh, kinds match the bridge, no setting removes a signature. Fix round 1 sent. Owner note: "Only when the app is locked" means no fresh Face ID for sensitive actions (an opt-in).
- 17:41 EST, hs232 fix round 2 (last): f152ab9 (gitlinks against the base tree; split index stops; any nested .git is a finding; no job text in reasons). Same defensive verifier resumed.

- 17:47 EST, hs232 round 2 verification: B1 and B2 closed (update-index gitlink, split index, renamed tree all named; base tree read from the main checkout with safe options; furlough, usdeed-notes and a real submodule base close; bridge 1371 ok). BLOCKING B3 new in round 2: close.py:215 lists symlinks to folders as unreadable folders, so a clone with one (any SwiftPM .build) never closes; fails closed. One-line fix given. Two rounds spent: HELD (home-server fabb202). claude-home not pushed.
- 17:47 EST, hs233 claimed (fabb202), dependency on 232 changed to file-only (232 held; its branch merges later); builder Opus 5.5 medium launched in /Users/zachshort/Developer/home-server-row-233-build.

## Held

- hs232 (since 17:47 EST): needs the owner to allow a third round for close.py:215 (list only real folders: add `stat.S_ISDIR(os.stat(d, dir_fd=dfd, follow_symlinks=False).st_mode)`), plus a symlink-to-folder test and the renamed-tree-plus-new-file test. Then verification, local land, then the owner's make bridge-install, then the claude-home push.

## Wakes

- 17:24 EST: usage 24.0% weekly. Landed: 199, 196. Agents: builder 197 (lane 1); builder hs232 fix round 2 (last). Waiting: 198 (197), hs233 (hs232). No launch.

- 16:53 EST: usage 21.0% weekly. Agents: Fable verifier of 196 round 4; builder hs232 fix round 1. Waiting: 197 (196), 198 (197), hs233 (hs232). No launch.

- 16:22 EST: usage 19.0% weekly. Landed: 199. Agents: builder 196 fix round 4; builder hs232. Waiting: 197 (196's files), 198 (197), hs233 (hs232). No launch.
