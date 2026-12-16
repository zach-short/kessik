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

## Close-out, 2026-12-16

Scope and choice: docs/design/job-gitfile-guard-2026-12-16.md (options A to D, probes, reversal).

What changed and why:
- Rules (JobStart.fileDenyRules): `Edit(**/*/.git)`, `Edit(.git/commondir)`, `Edit(**/.git/modules/**/commondir)`. A job can no longer make a file, folder or link named `.git` below its folder, or point a repo at another config folder through `commondir`. Not `Edit(**/.git)`: in the sandbox it closes the root `.git` and `git commit` exits 128 (probe).
- Detector (new Kessik/Features/Assistant/JobGitGuard.swift): a read-only Python check run over the admin login that lists a `.git` file, folder or link below the folder, gitlinks in the index (index v2, v3, v4, sha1 and sha256), files outside `.git` with a git config section or key that runs a command or loads a file, a root `commondir`, a changed root config with those keys, and new hooks. `summary` gives the owner plain words; a check that did not run or did not finish is never reported as clean. Names only, no config values.
- Safe options: `JobGitGuard.safeGitOptions` (`-c core.fsmonitor=false -c core.hooksPath=/dev/null --no-pager`), shown in the warning. Kessik runs no git after a job today.

Measured (sandbox probes, Claude Code 2.1.348, disposable repos): before, `sub/.git` and `sub2/.git` writes were allowed. After, both are denied at any depth, the Write tool on `sub3/.git` is denied, and commit, branch, switch and a second commit all exit 0. `git worktree add` fails before and after (`.git/worktrees` is not permitted in the sandbox). Detector speed: 384,094 files in 7.7 s with a start time.

Tests: 6 new tests in KessikTests/AssistantTests.swift plus the exact deny list. The guard tests run the real command on this machine's Python against inert files the test plants. 12 of 12 mutants are caught (rules: drop the rule, widen it to `**/.git`; detector: gitlink mode, `[core]` section, start-time filter, root `.git`, keys outside sections, case, gitfile, symlink, following links; words: silent when unchecked).

Left owed:
- Call the check when a job ends: Kessik/App/Shell.swift near the README verify (about line 1124), plus a recorded job start time. Neither is owned by this item.
- Bridge jobs: add the same three rules to claude-home/jobs/settings.job.json (home-server board).
- The owner's "Git glance" snippet (Kessik/Models/Models.swift:313) could take the safe options.
