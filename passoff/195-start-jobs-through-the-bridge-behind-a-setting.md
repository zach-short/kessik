# 195. Start jobs through the bridge, behind a setting that ships off

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator as a child of item 12, after a reconciliation of items 12 and 13 against main (12a692b). Item 12 stays OPEN as the integration row for the job card, results and close, which wait on home-server item 107.*

**Model: Default (Opus 5.5); independent review (significant risk). Lane C2. Waits on: home-server items 101, 106 (both landed), 108 (landed on home-server main 2430b9b, locally).**

## Why this exists

Every job the owner approves in the chat is still started by Kessik building a tmux command itself (`ChatView.approve` near :2021 and `start` near :2103-2126, `JobStart.claudeArguments` near :2112). Design 2.8 (docs/design/calm-workflow-2026-12-10.md) moves the start to the bridge on the mini: `bridge start` makes a clone on a `job/N` branch, installs the question and permission hooks of home-server item 108 and the stop hook of item 107, and leaves the main checkout untouched (live proof P5, 2026-12-16: job 21). Until Kessik starts jobs that way, none of the bridge's safety and question paths reach the owner's real jobs.

The bridge client already exists: `BridgeLink` (BridgeLink.swift:255-273: `previewStart`, signed `startTestJob`, verb `start`), used only by the test job sheet (item 144, TestJobStartSheet.swift).

## What is fixed

1. A new setting, "Start jobs through the bridge", default OFF, in Settings (with a `deny`-class entry in the AgentSurface registry, so the agent cannot change it). With it OFF, the current start path is unchanged byte for byte in behaviour.
2. With it ON, Approve calls `bridge start-preview` and then the signed `bridge start` for the approved card (the same signing as the test job), and the card and the task line follow the job the bridge started (its tmux session name and clone path come from the bridge's reply). `JobStart.check` and the second-layer checks run as now, before the start. Items 140, 141, 191, 193 and 194 keep working: the job folder for the git check is the clone path the bridge returns.
3. A bridge refusal (breaker on, disk below 10 GB, folder not trusted, a signature refused) shows the bridge's own reason on the card and starts nothing. Kessik never falls back to the old path silently.
4. The tmux-building and home-agent code in JobStart.swift stays (the OFF path uses it). Its removal is a later row, after the owner has used the ON path.

## Files it owns

Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/AssistantModels.swift, Kessik/Features/Assistant/JobStart.swift, Kessik/Features/Settings/SettingsView.swift, Kessik/App/AgentSurface.swift, KessikTests/BridgeTests.swift

## Done when

The Kessik gates are green. Tests: with the setting OFF the start path makes the same calls as before (a recorded-call test); with it ON, Approve makes exactly start-preview then a signed start for that card and nothing else, follows the returned session, and a refusal starts nothing and shows the reason; the setting is OFF by default and the agent registry marks it `deny`. Mutants: default ON, a fallback to the old path on refusal, an unsigned start, each fail a test. A live start through the installed bridge in ~/Developer/sandbox/kessik-test is owed to the owner (it needs the phone's approval key).

## Owner decisions this row does not take

- Whether to turn the setting on, and when to retire the old path.
- From the reconciliation: item 12's "one card that updates in place in the chat" against the primary-thread design (item 126: job detail lives in the Tasks tab, the chat keeps a task line); item 13's automatic "Answered for you" lines against the 2026-12-16 rule that the Answer pill appears only after a tap; and signed Allow and Deny in the app against item 113's choice of no buttons for permission prompts.

## Close-out, 2026-12-16

Built on Opus 5.5, branch row-195-build, from main 998d58b.

What was already present: the bridge client (`BridgeLink.previewStart`, `startTestJob`, `signed`), the target check and payloads (`Bridge.checkedStartTarget`, `signedStartPayload`, AssistantModels.swift item 144 section), and the tmux start in `ChatView.start`. Nothing of the setting or the chat's bridge path existed.

What changed and why:
- Setting "Start jobs through the bridge" (`SettingsKey.bridgeStart`, default `bridgeStartDefault = false`), in Settings > Tabs > Assistant. Registry entry `job.start-through-bridge`, class `deny` (`AgentDenied.bridgeStart`).
- The start step moved from `ChatView.start` into `JobStart.launch` / `startDirect` / `startThroughBridge` behind a `JobStartCalls` protocol (`LinkStartCalls` in BridgeLink.swift is the real one), so both paths are recorded in tests. `startDirect` is the old code, call for call.
- ON: connect, the repo list only when the home folder is unknown, `JobStart.check` (second layer), `start-preview`, the app's own target check, the signature (`start-freetext`, app unlock context, as item 144), `start`, then the clock read for the item 191 git check. The reply must name this job: number, `job-N` session, `job/N` branch, a clone named `job-N` in standard form, else it fails. `needs-trust` opens the job terminal as before; `exited` fails.
- A bridge refusal becomes `JobStart.Rejected("the bridge refused: <the bridge's first line, home shown as ~, at most 140 chars>")`, so the card's `start failed:` note (200 chars) keeps the whole reason. No path retries on tmux.
- Git check (141, 191, 193, 194): `JobGitCheck.Record.clone` keeps the clone; `JobGitCheck.folder(job)` is what the check reads and names, so a bridge job is checked in its clone. Tmux jobs keep `job.path`.
- `Bridge.StartScope` (`.test` keeps item 144's rules; `.job` checks an absolute standard path in ~/Developer named for the repo and a model in `JobStart.models`).

Measured: baseline on main (only the test added): SHA-256 of main's admin commands for one job (repo list, tmux start, clock) = c628aba00d5e9bafcf4e3f54480d981351e079eb7c2b57faf313e4222f5e8762. After: `testOffMakesMainsCalls` records the same hash, 4 calls (connect plus those 3). ON records exactly 5: connect, start-preview, sign, start, clock.
Mutants (one combined run, each caught by its own test): default ON (testTheSettingIsOff...), fallback to tmux on refusal (testARefusal...: tmux calls seen), unsigned start (testOnMakesExactly...: no approval, 4 calls), git check on main checkout (testTheGitCheckReadsTheClone...).
Gates: xcodegen ok; check-public clean; Kessik Home 680 tests, 1 skipped, 0 failures, exit 0; Kessik build succeeded; git diff --check clean.

Decisions to confirm (each one line to reverse):
- Effort: the bridge needs one and a card has none; `Bridge.jobEffort = "high"` for every bridge job. The tmux path passes no effort.
- The clock read after a bridge start is kept (one `date +%s`), so the git check reads only files changed since the start.
- With the setting ON, a typed "run a test task" no longer approves its card by itself (`runRequestedTest` returns); the card waits for a tap, because a bridge start is a signature. No README digest is tracked for a bridge job (the README check reads the main checkout, which a bridge job does not change), so it never shows as verified.

Left owed:
- A live start through the installed bridge in ~/Developer/sandbox/kessik-test, by the owner (needs the phone's approval key).
- MacLink.run has a 20 s limit (not owned here); a slow bridge start (fetch, clone, up to 8 s pane read) can time out after the job started. The card then says failed while the job runs; the bridge refuses a second start of the card.
- The home agent learns job ends from its own job-event hook, which the bridge's job settings do not install (item 107 territory), so the git check of a bridge job runs only once the job list shows the job ended.
- A main checkout under ~/Projects is refused by the bridge (shown as its reason).

Fix round 1 (review N1, N2): after `start` was sent, a timeout, an unreadable reply or a reply for another job now fails with "the bridge did not answer in time; job N may be running on the Mac in session job-N. Look before you do anything else" (or the reply variant), starts nothing else, and notes the expected clone `<home>/Developer/sandbox/jobs/job-N` (bridge/worktree.py `names`), so the git check of the failed card reads the clone. Only the bridge's own refusal notes no clone. N2: the `noteStart` glue moved from ChatView into `JobStart.launch` (ChatView passes its `JobGitCheck`), so it is tested: `testLaunchNotesTheCloneAndClockOnlyForABridgeStart`. Two mutants (no clone noted on timeout; no clone noted on a mismatched reply) each failed a test.

Sign-off, 2026-12-16. Builder: Opus 5.5 (Default, board tier), effort medium, branch row-195-build: 6486caf, fix 3d12a6a. Independent review (significant risk): Opus 5.5 medium: non-blocking at 6486caf; N1 (timeout after start) fixed in 3d12a6a. The setting ships OFF; turning it on is the owner's call after make bridge-install and one live job in kessik-test. Owner to confirm: thinking level high for bridge jobs. test-weakening.py: <coordinator fills>.
