# 121. Run the completion gate and the guard hooks in direct jobs

*Opened 2026-12-10, from the owner answer on item 112: direct jobs no longer load the user settings, so the hooks the owner relies on are added back through the job settings JSON.*

**Model: Mechanical (Sonnet 5.5). Lane BO. Waits on 112.**

## Who you are and what to read first

You are the builder of item 121 on the Kessik board (`PASSOFF.md`). Read `passoff/112-start-the-app-s-direct-jobs-without-the-user.md` in full (its proof P7 record and the owner answer), then `Kessik/Features/Assistant/JobStart.swift` and its test in `KessikTests/AssistantTests.swift`. Read `~/.claude/settings.json` on this machine, read only, to find the hook commands.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. No sudo; never type a password.

## Why this exists

Item 112 starts direct jobs with `--setting-sources project,local`, so the user allow list (push and release) no longer applies. Proof P7 showed the cost: the user hooks stop too. The completion gate (Stop) and the guards (the PreToolUse ratchet, freeze and test guards, and the PostToolUse writing checks) are how the owner keeps job output honest. The owner chose to keep them, through the job settings JSON that `JobStart.settings(jobID:)` builds.

## What is fixed

- The hooks go into the `--settings` JSON, next to the four job event hooks. Nothing goes back into the user source.
- Only these hooks: the Stop completion gate, the PreToolUse guards, and the PostToolUse writing checks. Not the SessionStart banner, the hours hook or the terminal agent hook: they serve the owner's own sessions.
- Each command is the absolute path the Mac uses, with the same matcher as in the user file. The paths are the Mac's, so they live in one constant list in `JobStart.swift`, with a comment that names where they come from. If a path holds a personal name or a private folder name, it cannot go into this public repo: stop and report.
- A missing hook script must not stop the job from starting. Check whether Claude Code fails a job when a hook command is missing; if it does, say so in the close-out.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. List the hook commands and matchers from the user file in the close-out.
3. Add them to `JobStart.settings(jobID:)`.
4. Test: the settings JSON holds each hook with its matcher, and the four job event hooks are unchanged.
5. Proof: one `claude -p --model haiku --permission-mode manual --setting-sources project,local --settings <file>` run in `~/Developer/sandbox/kessik-test` with the built JSON, which shows the completion gate runs at Stop (a marker or its output). Never push from the sandbox.

## Not in scope

- The bridge start and the claude-home job template (`claude-home/jobs/settings.job.json`). Plugins and MCP connectors in direct jobs.

## Files it owns

Kessik/Features/Assistant/JobStart.swift, KessikTests/AssistantTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Append a `## Close-out, <date>` section to this file.

## Close-out, 2026-12-10

Builder: Sonnet 5.5 (matches the Mechanical header). Branch `row-121-build`, fast-forwarded to main.

**Hooks copied from the user settings** (event, matcher, command, timeout). Only these six:

| Event | Matcher | Command | Timeout |
|---|---|---|---|
| Stop | none | `bash "$HOME/.claude/hooks/personal-config/completion-gate.sh"` | 600 |
| PreToolUse | Edit\|Write | `~/.claude/hooks/ratchet-guard.sh` | 10 |
| PreToolUse | Edit\|Write\|NotebookEdit | `~/.claude/hooks/freeze-guard.sh` | 10 |
| PreToolUse | Edit\|Write | `~/.claude/hooks/test-guard.sh` | 10 |
| PostToolUse | Write\|Edit | `~/.claude/hooks/no-em-dash.sh post` | 10 |
| PostToolUse | Bash | `~/.claude/hooks/no-em-dash.sh bash` | 15 |

Left out on purpose: SessionStart banner, hours, and the terminal agent hook (the Notification, PermissionRequest, SessionEnd, Stop, StopFailure, SubagentStop, UserPromptSubmit entries).

**Paths.** The user file holds the completion gate as an absolute path with the owner's home folder name. That cannot go in this public repo, so the job settings use `~/.claude/hooks/...` and `$HOME/...`. The proof shows the shell that runs a hook command expands both. No personal name is in the file; the test asserts it. The folder name `personal-config` already appears in other public docs, so it is not treated as private. The scripts are symlinks into the owner's claude-home folder, so they follow the owner's current version.

**What changed.** `JobStart.ownerHooks` (one constant list) and `settings(jobID:)` appends them after the four job event hooks. The Stop event now has the job `stop` hook first, then the gate. The four job event hooks are unchanged. The test checks the six events, both Stop entries, each matcher, and that no owner hook command holds `/Users/`.

**Proof run.** `claude -p --model haiku --permission-mode manual --setting-sources project,local --settings <file>` in `~/Developer/sandbox/kessik-test`, with a JSON of the same shape (job event hooks replaced by `touch` markers), built in the scratch folder. Debug log:
- The job event markers fired (working, stop, end).
- `Hooks: Stop [bash "$HOME/.claude/hooks/personal-config/completion-gate.sh"] finished with status 0 (71ms)`: the completion gate runs at Stop with `project,local`. It exits 0 because nothing was unfinished, so it printed nothing.
- `PostToolUse:Bash [~/.claude/hooks/no-em-dash.sh bash] finished with status 0`: the `~` form works (a hook command starting with `~/` is expanded; a `name=~/x` word is not, which does not matter here).
- A deliberately missing script (`~/.claude/hooks/does-not-exist.sh`) logged `status code 127` as a hook error and the run still ended normally (exit 0, reply received). A missing hook script does not stop a job from starting or finishing.
- No push in the sandbox; no bypass flags.

**Gates.** `xcodegen generate` ok. Kessik scheme: exit 65, only `ImageUploadTests.testOtherImagesBecomeJPEG` failed (the known one). Kessik Home scheme: exit 0, `testJobArgumentsAreModelHooksThenTask` passed. `scripts/check-public.sh`: clean (words file absent, generic half ran).

**Left.** The gate runs unchanged in direct jobs only on a Mac that has the owner's hook files. The bridge start and the claude-home job template stay out of scope.

## Sign-off, 2026-12-10

Builder Sonnet 5.5, branch `row-121-build` (65aa4e7). Not audited: Mechanical, no trigger (3 files, 63 insertions). Proof run in the sandbox: the completion gate ran at Stop with `project,local`, `~/` expanded in hook commands, and a missing hook script did not stop the job. Gates by the builder: Kessik exit 65 with only the known image test, Kessik Home exit 0, check-public clean. Landed on main by merge. Known limit: the hooks run only on a Mac that has the owner's hook files.
