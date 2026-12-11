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

## Close-out, 2026-12-11

Builder Opus 5.5 (matches the Default header), branch `row-134-build` from main 2226993. Claude Code 2.1.346. Item 113's pane read in Tmux.swift is unchanged.

**1. N7, closed.** `Tmux.startDetachedScript` now checks, for an assistant job (its arguments carry `--settings`, which only `JobStart.claudeArguments` builds), `[ -e <path>/.git ] && [ ! -L <path> ] && [ ! -L <parent> ]` right before `tmux new-session`, after the running-session check. A refused start prints `__KESSIK_NO_REPO__`, which `parseStart` reads as no answer, so `ChatView` throws "the Mac did not say whether it started" and the job does not start. Plain sessions and resumes are unchanged. Shell proof with a stand-in home folder: a missing folder and a symlinked folder printed the marker; a real repo went on to the start.

**2. N8, closed.** `reposCommand` skips an entry whose repo folder or org folder is a symlink (`[ ! -L "$p" ] && [ ! -L "${p%/*}" ]`). `parseRepos` drops a repo that sits inside another listed repo. Shell proof with a stand-in home folder: a symlinked repo in an org, a symlinked org and a symlinked `~/Projects` entry were not listed; a nested `orgrepo/child` was listed by the shell and is dropped by `parseRepos` (test).

**3. N9, closed.** The `parts.allSatisfy` check is removed: `path == job.path` after `standardizingPath` already refuses a path with an empty part. New test with `//` and a trailing `/`.

**4. MC, closed.** `testRepoListsAreKeptPerHomeFolder`: two home folders, each folder accepted only under its own home, and a new list for one home leaves the other as it was.

**5. Usefulness.** Proofs headless, `claude -p --model haiku --permission-mode auto --setting-sources project,local --settings "<json>"`, in a scratch clone `~/Developer/sandbox/scratch-134-a` of kessik-test (a folder under the session scratchpad is inside the `/private/tmp/claude-*/s` deny), removed after. Every `claude` run exited 0. Probe exit codes:
- Registries, shipped: `allowedDomains` is `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`. `npm view` 0, `npm install left-pad --cache "$TMPDIR/npm"` 0, `curl` npm and both PyPI hosts 0, `curl github.com` 56, `curl example.com` 56. `pip download` 1 (SSLCertVerificationError: pip's macOS trust store is closed in the sandbox, with or without the `/private/var/folders` deny); with `--use-deprecated=legacy-certs` 0. Python `urllib` to PyPI 0.
- Toolchain reads, proved and not shipped: with `allowRead` `~/Library/org.swift.swiftpm` and `~/Library/Caches/org.swift.swiftpm`, `ls` of each was 0 (so `allowRead` does reopen them under the `~/Library` deny), but `swift build` still exited 1: it writes the clang module cache and its atomic files in the per-user folder in `/private/var/folders`, and the SwiftPM caches stay unwritable. With `SWIFTPM_MODULECACHE_OVERRIDE` the manifest built and Swift Build then failed to write its own manifest in the repo (Code 513); `--build-system native` also 1. The reads add no working build, so they are left out. `~/Library/Developer` as a whole was not opened: it holds simulator device data and other repos' DerivedData. Plain `swiftc -module-cache-path "$TMPDIR/..."` 0, `xcrun --find` 0.
- Repo-local DerivedData: `xcodebuild -derivedDataPath .build/DerivedData build` of a macOS tool exited 65 (log store writes refused, the same per-user folder cause); the default DerivedData 65. Shipped as job instructions anyway (new `--append-system-prompt JobStart.instructions`, arguments now 12): build output in the repo, caches in `$TMPDIR`, pip with legacy certificates, no simulator tests (they stay outside the job), and report a refused build instead of working around it. Opening writes to `/private/var/folders` would widen item 123's write paths and could poison the owner's own module cache, so it is not done.
- Nested git rules, shipped (the Note): `Edit(**/.git/hooks/**)`, `Edit(**/.git/config)`, `Edit(**/.git/modules/**/config)`, `Edit(**/.git/modules/**/hooks/**)`. Bash write to `sub/.git/config` 1, to `sub/.git/hooks/pre-commit` 1, to `.git/config` 1; `git status` 0, `git commit` 0, `git commit` in the nested repo 0.
- Tools denied by name, shipped, all eleven that apply: `SendMessage`, `ListAgents`, `RemoteTrigger`, `Workflow`, `Monitor`, `DesignSync`, `CronCreate`, `CronDelete`, `CronList`, `ScheduleWakeup`, `PushNotification`. Stream-json init: all eleven in the tool list without the rules (22 tools), none with them (11 tools). Left out: `Edit(**/.claude/**)` from home-server item 229, because it matches the root `.claude/worktrees` where direct jobs keep worktrees.

**6. Reports.** N4: `ls /private/var/folders` was 0 and the job's own per-user temporary folder was listable; now `denyRead` holds `/private/var/folders`, and with it `ls` of both 1 while `swiftc`, `xcrun`, Python `tempfile`, npm, git and the `$TMPDIR` work above all stayed 0. The compiler caches that write there already failed before the deny. N5: in a clean login shell (`env -i HOME SHELL USER $SHELL -ilc env`) no variable name matches token, key, secret, pass, auth, cred or api, and the tmux global environment has none either (names only were read). N6, proposed, not opened: wk gates in a job need `~/.wk`; a read-only `allowRead` entry for it, after a check that it holds no credential.

**Tests.** New: `testJobDeniesTheAgentScheduleAndPushTools` (one assertion per tool), `testJobDeniesNestedGitConfigAndHooks`, `testJobSandboxOpensOnlyTheRegistriesAndKeepsBuildsInTheRepo`, `testRepoListsAreKeptPerHomeFolder`, `testAJobFolderWithAnEmptyPartIsRefused`, `testReposSkipLinksAndNestedRepos`, `testAJobStartsOnlyInARepoThatIsThere`. Updated literals in `testJobArgumentsAreModelHooksThenTask` and `testJobSettingsHoldTheSandbox`. Mutant run (no nested filter, no repo check, no `Edit(**/.git/config)`): exit 65, four tests fail as expected; reverted.

**Gates.** Kessik: exit 65, only `ImageUploadTests.testOtherImagesBecomeJPEG` fails. Kessik Home: exit 0, 346 tests, 0 failures. check-public: clean (generic half only; no personal words file in this worktree).

**Open.** A job resume from `JobsView` (`--resume` only) starts without the job settings or the repo check; that is outside this row's files. `ChatView` could show a named reason for `__KESSIK_NO_REPO__` with a new `StartResult` case (a `ChatView.swift` and `SessionsView.swift` change).

## Deep review and sign-off, 2026-12-11

Builder: Opus 5.5, branch row-134-build. No relay passes, no fix rounds. Reviewer: Fable 5.2, independent, read only. Verdict: one blocking finding, pre-existing, and non-blocking findings. Every done-when step is met; test-weakening: none; both changed test literals are real changes of the expected value.

Coordinator decision on the owner's behalf: land this row, because it closes N7, N8, N9 and MC and adds deny rules, and B1 is not a regression. B1 and N1 move to new rows.

- B1 (open, item 141): the nested `.git` Edit rules match only paths named `.git/config` and `.git/hooks`. A job can write a config with `core.fsmonitor` to any folder, write a gitfile `sub/.git` that points at it, and add the gitlink; the owner's next plain `git status` outside the sandbox runs the command. Proven by probe. Home-server bridge jobs have the same gap.
- N1 (open, item 142): a job restored from the Jobs page runs `claude --resume` with no job settings, so it has the owner's settings, no sandbox and the owner's allow list (JobsView.swift:264).
- N2 (open): the registry hosts are an exit for repository content (a job can publish to npm with its own token). Kept open for the jobs to do ordinary work; the residual risk is recorded here.
- N3 (open): writes to a nested `.claude/settings.json` are allowed; a later session started in that folder would load them.
- N4 (open): the job marker is the string `--settings` in the arguments.
- N5 (open): the N7 and N8 checks cover the folder and its parent only.
- N6 (open): an org folder that is a repo hides the repos inside it.
- N7 (open): the instructions name `xcodebuild -derivedDataPath`, which still exits 65 in the sandbox, and state the pip flag as always needed.

Landed on main by fast-forward, base unmoved, gates as the builder ran them.
