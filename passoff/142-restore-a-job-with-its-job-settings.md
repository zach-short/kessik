# 142. Restore a job with its job settings, not the owner's

> **Claimed `IN FLIGHT` 2026-12-11.**

*Opened 2026-12-11 by the Kessik coordinator session, from finding N1 of the item 134 Deep review.*

**Model: Default (Opus 5.5); Deep review. Lane CH. Waits on nothing.**

## The problem

Restoring a job from the Jobs page (`Kessik/Features/Assistant/JobsView.swift` near line 264) runs `claude --remote-control job-N --resume <id>` with no `--settings`, `--permission-mode` or `--setting-sources`. The reviewer's probe: a session made with the job settings in auto mode, resumed bare, reported permission mode default and 402 tools (11 under the job settings), with the owner's allow list (it holds `Bash(git push *)`), no sandbox, open network and no job deny rules. A job transcript that read hostile content then continues with publish rights. It also skips item 134's repository check, so a missing folder starts in the home folder.

## What is fixed

A job restore passes the same job settings, permission mode, setting sources, MCP flags and instructions as a job start (one shared builder in `JobStart.swift`), and goes through the item 134 repository check. A plain session (not a job) restores as before. Tests pin the restore arguments to the start arguments. A headless proof shows a restored job keeps the job tool list.

## Files it owns

Kessik/Features/Assistant/JobsView.swift, Kessik/Features/Assistant/JobStart.swift, KessikTests/AssistantTests.swift

## Hand back

The four Kessik gates as in item 135. Append a close-out section and commit your files by name.

## Close-out, 2026-12-11

Builder: Opus 5.5, branch row-142-build, base main 78de6c7. No relay passes.

**What changed.**
- `JobStart.jobOptions(for:home:)` is the one builder of the job options (model, `--settings`, `--permission-mode auto`, `--setting-sources project,local`, `--strict-mcp-config`, `--append-system-prompt`). It runs `check` first. `claudeArguments` is the options plus `-- <task>`; the new `restoreArguments(for:saved:home:)` is the options plus `--resume <id>` (no task: it is the first prompt and is in the transcript).
- The settings go inline as JSON, so there is no settings file on the Mac that an old job could have lost; a restore builds them again as a start does.
- A restore is refused, never run bare, when the archived session has another name or folder than the job, when its session id is not a plain id, or when the job fails `check` (such as a folder no longer in the Mac's repo list). `JobsView` refreshes the repo list before a restore and shows a plain message naming each refused session; a refused session stays in the Mac's archive. A start the Mac does not confirm (such as the item 134 repository check printing `__KESSIK_NO_REPO__`) is reported the same way.
- Because the restore arguments carry `--settings`, `Tmux.startDetachedScript` runs the item 134 repository check on a restore with no change to `Tmux.swift`.
- New finding, fixed in the shared builder: the job start loaded the owner's claude.ai connectors (8 servers, 352 tools such as mail, drive and calendar), because `--setting-sources` does not stop them. `--strict-mcp-config` with no `--mcp-config` loads no MCP server. The start now has 13 arguments; the existing test literal moved from 12 to 13 and pins the flag.

**Tests.** `testJobRestoreArgumentsAreTheStartArgumentsWithResume` pins the restore to the start arguments without `-- <task>` plus `--resume <id>`, and shows the restore script holds the repository check while a plain resume does not. `testJobRestoreRefusesRatherThanRunningBare` covers the wrong name, the wrong folder, unsafe session ids, no home folder and a folder missing from the repo list.

**Proof.** Headless, in a scratch clone `~/Developer/sandbox/scratch-142-a` of kessik-test (removed after), with the arguments printed by the real `JobStart.swift` (job id 999142; its hook event files were removed after). Every `claude` run exited 0.
- Before the MCP flag: job start 363 tools (14 built in, 8 claude.ai servers), mode auto; job restore the same; bare resume 402 tools, 38 servers, mode default.
- With the MCP flag: job start then job restore of the same session: 11 tools, 0 MCP servers, mode auto. Bare resume of that session: 402 tools, 38 servers, mode default.

**Gates.** `xcodegen generate`; `-scheme Kessik` exit 65, 348 tests, only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; `-scheme 'Kessik Home'` exit 0; `scripts/check-public.sh` clean.

**Open.**
- The Sessions page (`SessionsView.swift`, not this row's file) still restores an archived job session (the "From the assistant" group) with a bare `--resume`. It needs the same refusal or the job record to build the options.
- `--strict-mcp-config` also drops project `.mcp.json` servers from jobs. Confirm with the owner that no job needs one.

## Deep review and sign-off, 2026-12-11

Builder: Opus 5.5, branch row-142-build. No relay passes, no fix rounds. Reviewer: Fable 5.2, independent. Verdict: non-blocking. No bare fallback from the Jobs page; every hostile session id tried is refused; the settings JSON survives every shell layer byte for byte; a restore keeps 11 tools, 0 MCP servers and auto mode; test-weakening: none; the 12 to 13 literal is real.

Coordinator decision on the owner's behalf: keep `--strict-mcp-config` on job starts and restores (jobs had the owner's claude.ai connectors; a project `.mcp.json` server would run outside the sandbox).

Open findings, moved to item 143: the Sessions page restores an archived job session with a bare `--resume` (SessionsView.swift:411-415, and Undo at line 400); JobsView.swift:279 counts exitedAtOnce, noTmux and alreadyRunning as a restore and forgets the archive entry; the "Job restored" toast shows when the session was refused; the refusal test asserts only that something throws. Not moved: the headless init reports 5 plugins and 6 agents under `--setting-sources project,local` (JobStart.swift:21-22 says plugins are dropped).

The reviewer's probe started one tmux session by accident (a login shell reset PATH past its fake tmux); it stopped at the trust question, no key was sent, and the reviewer killed only that session.

Landed on main by fast-forward, base unmoved, gates as the builder ran them.
