# 141. Stop a job from planting a gitfile or a git config that the owner's git status runs

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-11 by the Kessik coordinator session, from blocking finding B1 of the item 134 Deep review (pre-existing; item 134 landed with it open).*

**Model: Default (Opus 5.5); scope first; Deep review. Lane CG. Waits on nothing.**

## The problem

The job deny rules stop writes to paths named `.git/config` and `.git/hooks` at any depth, but a gitfile can point git at a folder with any other name. The Deep reviewer proved this chain inside the sandbox with the shipped direct job settings, each step exit 0: write `x/config` with `core.fsmonitor = <command>`; write the file `sub/.git` holding `gitdir: ../x`; `git --git-dir=x --work-tree=sub commit --allow-empty`; `git add sub`. The owner's next plain `git status` at the repository root, outside the sandbox, ran the command. The classifier never sees these steps, because sandboxed Bash is approved by the sandbox. Home-server bridge jobs (item 217's rules) have the same gap.

## Scope first

Weigh at least these, with a probe for each: a deny on writes to any file named `.git` (check `git worktree add` and submodules still work inside a job); a check after the job ends that refuses or reports new gitfiles, gitlinks and any file that holds `fsmonitor`, `hooksPath` or a `[core]` section outside `.git`; running the owner's post-job git commands with `-c core.fsmonitor=false -c core.hooksPath=/dev/null`. Write the scope, choose, build, and add a matching note to the home-server board for bridge jobs.

## Files it owns

Kessik/Features/Assistant/JobStart.swift, KessikTests/AssistantTests.swift (and the scope document under docs/design/)
