# 134. Close the item 123 follow-ups for auto mode jobs

> **Claimed `IN FLIGHT` 2026-12-11.**

*Opened 2026-12-11 from the third Deep review of item 123 (direct jobs start in auto mode, inside deny rules and the sandbox). Item 123 landed with these open.*

**Model: Default (Opus 5.5); Deep review. Lane BZ. Waits on 113 and 123.**

## What to read first

`passoff/123-let-direct-jobs-edit-inside-their-repo-without-asking.md` in full (the prompt, the board decisions, both fix rounds, the sign-off), then `Kessik/Features/Assistant/JobStart.swift`, `Kessik/SSH/Tmux.swift` and `KessikTests/AssistantTests.swift`.

Session rules: files have no em dashes, no contractions, no emojis, straight quotes. The repo is public: no personal names, no home folder names, no private data. Commit only your own files, by name. No Co-Authored-By trailer, no "Generated with". Do not push and do not merge into main. Do not edit PASSOFF.md or HANDOFF.md. No sudo. Never start a real job. Proofs run headless (`claude -p --model haiku --permission-mode auto`) in a scratch folder you make, exit codes only.

## Why this exists

The owner wants jobs to do ordinary work alone, and never to reach the owner's private data. Item 123 closed the large holes; these are the remaining edges, plus the paths that make ordinary jobs useful.

## Do these, in order

1. N7 (most serious): `tmux new-session -d -c <path>` with a missing folder runs the job in the home folder. In the start command, refuse to start when `<path>/.git` is absent, before `tmux new-session` (Tmux.swift:146). Test it.
2. N8: `reposCommand` follows symlinks, so a symlinked entry makes its target the working folder. Skip symlinked entries (`[ ! -L ... ]`) and drop entries that sit inside another listed repo. Test it.
3. N9: remove the dead `parts.allSatisfy({ !$0.isEmpty })` check (JobStart.swift:53), or make it live.
4. MC: add a test with two home folders, so `knownRepos` is pinned per home.
5. Usefulness, each with a proof run, none widening item 123's closed paths: toolchain reads (`~/Library/Developer`, the SwiftPM caches; prove that `allowRead` reopens them under the `~/Library` deny), repo-local build output (`xcodebuild -derivedDataPath .build/DerivedData` in the job's instructions), and the registry domains `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`. No `github.com`. Keep Xcode simulator gates outside the job.
6. Report on N4 (`/private/var/folders` listing; deny it only if compiler caches still work), N5 (check that the tmux start environment holds no token variable) and N6 (wk gates inside a job need `~/.wk`; propose, do not open).

## Not in scope

N2 (the ratchet-guard and no-em-dash hooks follow a symlink) is a claude-home change, not this repo. Bridge jobs. Any change to the deny lists of item 123 except additions.

## Files it owns

Kessik/Features/Assistant/JobStart.swift, Kessik/SSH/Tmux.swift, KessikTests/AssistantTests.swift

## Hand back

`xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); the same with `-scheme 'Kessik Home'` exits 0; `scripts/check-public.sh` clean. Append `## Close-out, <date>` with the proof exit codes.

## Note, 2026-12-11 (from the Deep reviews of home-server item 217)

Kessik direct jobs carry `Edit(.git/hooks/**)` and `Edit(.git/config)` (`Kessik/Features/Assistant/JobStart.swift:85`). Those match only the job folder's root. The second Deep review of home-server item 217 showed that a plain `git status` in a superproject runs a nested repository's `core.fsmonitor` and hooks, so a file-tool write to `sub/.git/config` rests on the classifier alone. Home-server item 217 fix round 2 added `Edit(**/.git/hooks/**)`, `Edit(**/.git/config)`, `Edit(**/.git/modules/**/config)` and `Edit(**/.git/modules/**/hooks/**)` beside the root forms. Add the same four to the direct job settings in this row, with a test. Do not use `Edit(**/.git/**)`: Edit rules also bind sandboxed Bash, so it would stop `git commit`. The same reviews also denied `SendMessage`, `RemoteTrigger`, `CronCreate`, `CronDelete`, `ScheduleWakeup`, `PushNotification` and `Workflow` by name in bridge jobs; consider the same for direct jobs.
