# 112. Start the app's direct jobs without the user settings, and deny push, release and sudo in their settings

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Mechanical (Sonnet 5.5). Lane BF. Waits on 111; proof P7, which this row runs first.**

## Who you are and what to read first

You are the builder of item 112 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-0b of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Mechanical (Sonnet 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, section 1 (findings F1 and F3), section 11 (the `--setting-sources` row and "Job-written settings") and section 13 (proof P7).
3. `docs/design/calm-workflow-2026-12-10.md` section 2.3 (why a Bash deny is not a boundary) and section 11.
4. Item 111's close-out (`passoff/111-start-the-app-s-direct-jobs-in-the-asking.md`).
5. `Kessik/Features/Assistant/JobStart.swift` and `KessikTests/AssistantTests.swift`.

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

Every job that Kessik starts inherits the user allow list, which holds push and release rules (finding F1, the allow-list half). `--settings` cannot remove a user allow rule, but `--setting-sources` can stop the user settings from loading at all (finding F3). This row makes the jobs that run today narrower until the bridge start replaces the direct path.

## What is fixed

Read these before changing anything; do not reopen them.

- `claude --help` at 2.1.345: `--setting-sources` is a comma-separated list of the sources to load (`user`, `project`, `local`). A bogus value is refused; an empty value passes the parser.
- Direct jobs start with `--setting-sources project,local` (no `user`), plus `--settings <json>` as today, plus item 111's `--permission-mode manual`.
- The settings JSON gains `permissions.deny` rules for push, release and sudo (for example `git push`, `gh release` and `sudo` forms). Check the rule syntax in the current Claude Code permissions docs with Context7 before you write it; if Context7 is not present, say so and use the syntax the job template in claude-home uses.
- A Bash deny is not a boundary (`git -C . push` passes a `git push *` deny, calm 2.3). The deny rules are a second layer only. Say this in a code comment and in the close-out. The real close is the bridge start: home-server item 173, then Kessik item 12.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Proof P7, before any code: on `~/Developer/sandbox/kessik-test` with `haiku`, start a session with an empty `--setting-sources` and one with `project,local`, each with a `--settings <job file>`. Record: a `Bash(git push *)` allow in the user settings does not apply; the `--settings` file still loads; hooks from `--settings` still run (the job event fires); and what else stops loading (user hooks, memory files, output style, vim mode). Write the record in the close-out.
3. If P7 shows that `--settings` or its hooks stop loading with `project,local`, stop and report. Do not ship a start that loses the job hooks.
4. Add `--setting-sources project,local` to `claudeArguments`, before `--`.
5. Add the deny rules to the settings JSON.
6. Tests: the exact argument order, and the deny rules present in the settings JSON.

## Ask before building

**owner's call**, only if P7 shows it: if dropping the `user` source also drops something the owner relies on in jobs (the completion gate hook, the user rules files, an output style), stop after step 2 and put the list to the owner. Either answer may be no. Steps 4 to 6 wait for the answer.

## Not in scope, whoever asks

- The bridge start or its template, and any home-server file.
- The permission mode (item 111).
- `--setting-sources` with an empty list on this direct path: that is for bridge jobs (home-server item 208).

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

What the owner should see: A job started from the app no longer gets the user allow rules; a `git push` in it asks or is refused.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.

## Close-out, 2026-12-10

**Stopped after step 2 (proof P7). Steps 4 to 6 are not built. This needs the owner's call.**

Builder: Sonnet 5.5 (matches the Mechanical header). Branch `row-112-build`, fast-forwarded to main. No code changed.

**P7 record.** Claude Code 2.1.345. All runs: `claude -p --model haiku --permission-mode manual --output-format stream-json --verbose`, working folder the sandbox repo `~/Developer/sandbox/kessik-test`, a scratch `--settings` file with `UserPromptSubmit`, `Stop` and `SessionEnd` hooks that append a line to a marker file, plus `permissions.disableAutoMode`. Prompt (read from stdin): run the Bash command `git push --help | head -3`. The user settings file holds the allow rule `Bash(git push *)`; it was only read, never edited.

1. No `--setting-sources` (control): the Bash call ran and returned the help page. Marker file: `working`, `stop`, `end` (the `--settings` hooks fired).
2. `--setting-sources project,local`: the same call was refused: "This Bash command contains multiple operations. The following part requires approval: git push --help", `is_error` true. The user allow rule did not apply. Marker file: `working`, `stop`, `end` (the `--settings` file loaded and its hooks fired). A note: the refusal came for the `git push --help` part of a pipe; a plain command would ask, and in `-p` an ask is a refusal.
3. What else stopped loading with `project,local`, from the init event of each run: tools 402 to 28, skills 103 to 24, slash commands 139 to 60, MCP servers (the connectors and the small-business plugin servers) all gone, plugins from the user `enabledPlugins` gone (the `agent-status` plugin and others). Output style stayed `default` in both runs (the user file sets none). A rules check ("do your instructions mention graphify, ASD-STE100, wk worktrees", yes or no): control answered yes, yes, no; `project,local` answered yes, no, no. So the user rules text (the ASD-STE100 style rule) no longer loads. The `graphify` answer stayed yes with the sources dropped; I cannot say why (a skill or plugin listing is possible), so I do not claim it. Vim mode: not tested (the user file sets no editor mode).
4. User hooks: the user settings file defines these hooks, so by its own definition they stop loading with the `user` source gone: the Stop completion gate `completion-gate.sh`, the PreToolUse guards (`ratchet-guard.sh`, `freeze-guard.sh`, `test-guard.sh`), the PostToolUse `no-em-dash.sh` checks, the SessionStart banner, the `hours auto` hook, and the terminal agent hook. I did not observe a user hook fail to fire directly. This is inferred from the file, not shown.
5. Not tested: the empty `--setting-sources ""` value (out of scope on this direct path), and the mini's own user settings (this run used this machine's file; the mini may differ).

**What stays good.** The `--settings` file and its hooks load under `project,local`, so the job event hook would keep working. The user allow rule for push stops applying. The row's main aim works.

**Owner's call (the list the row asks for).** Dropping the `user` source also drops: (a) the completion gate Stop hook and the other user hooks above; (b) the user rules text (the chat style rule and the other rules files, as far as the ASD-STE100 probe shows); (c) all user plugins, MCP connectors and most skills in the job. Decide: ship `--setting-sources project,local` and accept the loss, or keep `user` and leave the push allow rule open until the bridge start (home-server item 173, then Kessik item 12). A third option for a later row: keep needed hooks by adding them to the `--settings` JSON. Steps 4 to 6 wait for the answer.

**Note for steps 5 and 6 when they run.** A Bash deny is not a boundary (`git -C . push` passes a `git push *` deny, calm 2.3). The deny rules are a second layer only; the real close is the bridge start.

**Gates.** Not run: no code changed.

## Owner answer, 2026-12-10

Ship `--setting-sources project,local` now, and add the needed hooks back: a follow-up row (item 121) puts the completion gate and the guard hooks into the job settings JSON. Steps 4 to 6 go ahead.

## Close-out, 2026-12-10 (build, after the owner's answer)

The owner answered: ship `--setting-sources project,local` now; the hooks return in item 121. Built steps 4 to 6.

**What changed.** `JobStart.claudeArguments` now returns `--model <m> --settings <json> --permission-mode manual --setting-sources project,local -- <task>` (10 entries). `JobStart.denyRules` holds `Bash(git push)`, `Bash(git push *)`, `Bash(gh release *)`, `Bash(sudo)` and `Bash(sudo *)`, and `JobStart.settings` writes them as `permissions.deny` next to `disableAutoMode`. The rule syntax is the one the owner's own allow rules use (Context7 was not available in this session). `testJobArgumentsAreModelHooksThenTask` asserts the new order, the count and the deny rules.

**A Bash deny is not a boundary.** An option before the verb passes a deny on the plain form (`git -C . push`). The deny rules are a second layer only. The real close is the bridge start (home-server item 173, then Kessik item 12).

**Gates.** `xcodegen generate`: created. Kessik: exit 65, only `ImageUploadTests.testOtherImagesBecomeJPEG` failed. Kessik Home: exit 0, TEST SUCCEEDED. `scripts/check-public.sh`: exit 0, clean.

**Left.** Jobs lose the user hooks (completion gate, guards), user rules text, plugins and connectors until item 121. Not run: P13-style real job start.

## Sign-off, 2026-12-10

Builder Sonnet 5.5, branch `row-112-build`, stopped at the owner's call after proof P7 and resumed after the answer. Not audited: Mechanical, no trigger (3 files, 29 insertions). Gates by the builder: Kessik exit 65 with only the known image test, Kessik Home exit 0, check-public clean. Landed on main by merge. Owed: the hooks come back in item 121; a real direct job with the new arguments is not yet run (proof P13 of item 111 covers it).
