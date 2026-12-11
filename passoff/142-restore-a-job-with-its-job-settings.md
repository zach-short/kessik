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
