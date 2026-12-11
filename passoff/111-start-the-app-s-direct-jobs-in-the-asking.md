# 111. Start the app's direct jobs in the asking permission mode with auto mode off

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Light (Haiku 5.5). Lane BE. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 111 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-0 of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Light (Haiku 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, section 1 (the table row "Permission mode of those jobs" and findings F1 and F2), section 11 (the `--permission-mode` row) and section 13 (proof P13).
3. `Kessik/Features/Assistant/JobStart.swift` and `KessikTests/AssistantTests.swift` (the test `testJobArgumentsAreModelHooksThenTask`, near line 81 on 2026-12-10).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes.
- Public repository: no personal names and no private data. Say "the owner".
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- No sudo. Never type a password. A step that needs root is a command the owner runs; print it, do not run it.
- Email, calendar, messages, facts and uploaded files stay on the mini and go only to local models.
- Money never becomes autonomous. Passwords and sudo go only through the narrow paths (owner answer Q-A): named root commands through the root broker, a password manager hand-off the owner approves per item on the phone, scoped tokens per service. No general password or sudo power.
- Stakes: the paid projects are listed in the "Stakes" section of `~/Developer/zach-short/library/projects.md`; every other project is a passion project, and a project not on the list counts as paid. Do not copy project names from that list into a public file.
- Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

Jobs that Kessik starts today pass no permission mode (`JobStart.swift:18-20`). If the Mac's Claude Code starts a terminal session in auto mode, a model classifier approves the prompts of those jobs, which breaks the rule that no model approves a permission prompt (finding F1 of the scope). This row closes that half of F1 with one argument and one settings key. It is the smallest first row of item 109 and waits on nothing, so it can build first.

## What is fixed

Read these before changing anything; do not reopen them.

- `JobStart.claudeArguments` returns `--model <m> --settings <json> --permission-mode manual -- <task>`: the new pair goes after `--settings <json>` and before `--`, so the task can still never be read as a flag.
- The mode is `manual`, not `default` (finding F2: `claude --help` at 2.1.345 lists `acceptEdits`, `auto`, `bypassPermissions`, `manual`, `dontAsk` and `plan`; `default` is still accepted but no longer listed).
- The settings JSON that `JobStart.settings(jobID:)` builds gains `"permissions": {"disableAutoMode": "disable"}` next to `hooks`. Keep `.sortedKeys` and `.withoutEscapingSlashes`.
- This closes the mode half of F1 only. A permission mode decides only what happens to a call that no rule matches; it removes no allow rule. The inherited user allow list stays open until item 112 and, for good, until the bridge start (home-server item 173, then Kessik item 12).
- Never `auto`, never `bypassPermissions`, and never `acceptEdits` on this direct path: the job folder is the main checkout, where an edit to a git hook or a settings file runs code as the owner (scope N10).

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Add `--permission-mode manual` to `claudeArguments` as above. Reason: the mode that asks, so no classifier approves.
3. Add the `permissions.disableAutoMode` key to the settings JSON. Reason: a second layer if a later change drops the flag.
4. Update `testJobArgumentsAreModelHooksThenTask`: assert the exact argument order (`--model`, model, `--settings`, JSON, `--permission-mode`, `manual`, `--`, task) and that the settings JSON holds `permissions.disableAutoMode == "disable"`.
5. Proof P13, the gate of this row: start one direct job with the exact argument list the test asserts, on `~/Developer/sandbox/kessik-test` with the `haiku` model, in a tmux session; read the mode line at the bottom of its pane with `tmux capture-pane -p`; it must be the asking mode, not auto. End the session. Write the pane line in the close-out. If you cannot start a session, say so in the close-out and give the owner the one step to do it from the app.

## Ask before building

None. Every choice in this row is fixed by the scope.

## Not in scope, whoever asks

- Settings sources and deny rules (item 112).
- The bridge start, its template or any home-server file.
- Any other argument or any other mode.

## Files it owns

Kessik/Features/Assistant/JobStart.swift, KessikTests/AssistantTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

What the owner should see: A job started from the app shows the asking mode in its terminal, not auto mode.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.

## Close-out, 2026-12-10

**What changed.** `JobStart.claudeArguments` now returns `--model <m> --settings <json> --permission-mode manual -- <task>`. The `manual` pair sits after `--settings <json>` and before `--`. `JobStart.settings(jobID:)` now adds `"permissions": {"disableAutoMode": "disable"}` next to `hooks`. The sorted-keys and unescaped-slash options are unchanged. `testJobArgumentsAreModelHooksThenTask` asserts the full order (8 entries), the `manual` value, and `permissions.disableAutoMode == "disable"`.

**Gates.**
- `xcodegen generate`: created the project.
- `xcodebuild test -scheme Kessik`: exit 65 with `ImageUploadTests.testOtherImagesBecomeJPEG` as the only failure. The assistant test passed.
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, `** TEST SUCCEEDED **`.
- `scripts/check-public.sh`: exit 0, `check-public: clean.` The personal word list was skipped because `Config/personal-words.txt` is not in this worktree. Only the generic half ran.

**P13 not run.** The gate step starts a real job in tmux. The build brief forbids starting a real job, so the step did not run. The owner must run it: start one direct job with the test's argument list in `~/Developer/sandbox/kessik-test` on the `haiku` model, then read the mode line with `tmux capture-pane -p`. The line must show the asking mode, not auto.

**Left open.** The inherited user allow list still applies. That is item 112, and the bridge start (home-server item 173, then Kessik item 12).

## Sign-off, 2026-12-10

Builder Haiku 5.5, branch `row-111-build` (8d8d76a). Not audited: Light, no trigger (2 code files, 26 insertions; no number claimed). The board session read the diff against the prompt and checked `manual` in `claude --help`. Gates by the builder: Kessik exit 65 with only the known image test, Kessik Home exit 0, check-public clean. Landed on main by merge; main had moved with board files only.

Owed: proof P13, one real direct job started from Kessik, with its mode line read in tmux. The builder may not start a real job. The owner runs it once, as the close-out says.

## Proof P13, 2026-12-10

The owner started one direct job from Kessik Home (job 6, `kessik-test`, Haiku) through a handoff card. The board session read the job's process arguments and pane on the mini: `--permission-mode manual --setting-sources project,local`, the settings JSON with `disableAutoMode: disable` and the deny list from item 112. The job's first Bash write (`printf ... >> README.md`) stopped at "Do you want to proceed?", so the job asks and no classifier approves. P13 passes.

## Owner direction, 2026-12-10 (later): auto mode

The owner chose auto mode for all tasks ("all tasks should be started in automode"). Item 123 switches direct jobs to `--permission-mode auto` and drops `disableAutoMode`; the settings-source and deny parts of items 111 and 112 stay.
