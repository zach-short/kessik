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
