# Job gitfile guard (item 141), 2026-12-16

## The gap

A direct job may write anywhere in its folder except the paths its deny rules close. Before this item they closed
`.git/config` and `.git/hooks` at any depth, but git can be pointed at a folder with any name: a file named `.git`
(a gitfile) or a `commondir` file names the folder, and a gitlink in the index makes the owner's `git status` enter
it. A config there can set `core.fsmonitor` or `core.hooksPath`, which git runs as the owner, outside the sandbox.
(Item 134 Deep review, finding B1. No reproduction was written or run for this item.)

## Options

| Option | Covers | Costs |
| --- | --- | --- |
| A. Deny `Edit(**/.git)` | Every file or folder named `.git` | It closes the root `.git` and all under it: `git commit` and `git branch` exit 128 in the sandbox (probe below). Not usable. |
| B. Deny `Edit(**/*/.git)`, `Edit(.git/commondir)`, `Edit(**/.git/modules/**/commondir)` | A gitfile, a nested `.git` folder or link at any depth below the job folder; a root or submodule `commondir` | A job cannot `git init` or `git clone` into a subfolder, or work inside a nested repo that has its own `.git` folder. `git worktree add` already fails in the sandbox without this rule (it cannot create `.git/worktrees`), so nothing that works today stops. |
| C. A check after the job, in Kessik | Reports a `.git` file, folder or link below the folder, a gitlink in the index, a file outside `.git` with a `[core]`, `[include]`, `[includeIf]`, `[filter]`, `[pager]` or `[credential]` section or a `fsmonitor`, `hooksPath`, `pager`, `sshCommand`, `askPass`, `textconv` or `include` key, a root `commondir` or `gitdir` file, a changed root config with those names, a new hook | One read of the folder over the admin login. It reports itself incomplete, never clean, when it stops at a limit, finds more than 200 items, cannot open a file or folder, fails, or when the job folder's own `.git` is a file (a linked worktree or a submodule: the real git folder is elsewhere and is not read). Names and the gitfile line are shown as one visible line of at most 200 characters (control and direction characters become `?`). With a start time, any change to the root `.git/config` is reported, since a job's own tools cannot write it. With the job start time it reads only files changed since then (384,094 files in 7.7 s on the largest local repo); without it, it stops at 256 MB read or 12 s and says the check is incomplete. It reports; it does not delete. A Markdown file that shows a git config example is flagged if the job changed it. |
| D. Safe options on git that Kessik runs after a job (`-c core.fsmonitor=false -c core.hooksPath=/dev/null --no-pager`) | fsmonitor, hooks and pager on that one command | Kessik runs no git after a job today (no git command in Kessik/ outside the owner's "Git glance" snippet, Kessik/Models/Models.swift:313). Options do not stop a gitfile from choosing the repo, a filter driver, or an include, so they are a last layer only. |

## Choice

B and C, with D as the words the owner sees. B closes the writes that the B1 chain needs, keeps the root repo
writable for commit and branch, and was checked in the sandbox (below). C is the second layer for any rule that
misses a case, for jobs started before this change, and for bridge jobs until their rules match. D is
`JobGitGuard.safeGitOptions`, shown in the report so the owner has a safe command while the folder is unchecked.

Sandbox probes (Claude Code 2.1.348, `claude -p --settings <probe>` in disposable repos under the scratch folder,
ordinary git work and plain text writes only):

| Step | Before (main rules) | A: `**/.git` | B (shipped) |
| --- | --- | --- | --- |
| `git commit`, `git branch`, `git switch`, second commit | 0 | 128 | 0 |
| `git worktree add` (in the folder and under `.claude/worktrees`) | fails (`.git/worktrees` not permitted) | fails | fails |
| write `sub/.git`, `deep/a/.git` | allowed | denied | denied |
| `mkdir sub2/.git` | allowed | denied | denied |
| write `.git/commondir`, `.git/modules/s/commondir` | allowed | denied | denied |
| write `.git/info/exclude`, `.git/modules/s/HEAD`, an ordinary file | allowed | denied (exclude) | allowed |
| Write tool on `sub3/.git` | allowed | not run | denied ("in a directory that is denied") |
| Fix round 1, case forms: write `sub/.GIT`, `subb/.Git`, `mkdir sub2/.Git`, `.git/COMMONDIR` | not run | not run | denied |
| Fix round 1: Write tool on `sub3/.GIT` | not run | not run | denied |

The Mac's volume is case-insensitive, so `.GIT` answers git's lookup of `.git`. Case forms were refused at the
permission check (probe). Whether the sandbox alone refuses them is not established; the check after the job covers
them once it is called. The check compares the name without case. No extra rules were added.

## What is not covered

- The post-job check is built and tested (`Kessik/Features/Assistant/JobGitGuard.swift`), but it is not yet called
  when a job ends: the job-end flow is in `Kessik/App/Shell.swift` (next to the README test verify, about line 1124),
  which this item does not own, and `Assistant.Job` has no start time. The hook: when `TaskRules.canVerify(job)` first
  holds, call `JobGitGuard.check(path: job.path, since: <start time Kessik recorded when it started the job>, link:)`
  and post `JobGitGuard.summary(report, folder:)` to the job's chat when it is not nil.
- A job that renames the root `.git` folder, edits its config and renames it back was not probed (no attack
  reproductions). The check reports a changed root config with a command key and new hooks, so it would show.
- A gitlink whose path has no `.git` is reported but does nothing on `git status`; `git submodule update` by the owner
  would act on it.
- Case forms were refused at the permission check (probe). Whether the sandbox alone refuses them is not established;
  the check after the job covers them once it is called.
- N4: the times in index entries are written by the job, so the start-time filter on gitlinks trusts job-written data
  (a gitlink with zero times is always reported).
- N6: the check reads only the job folder, not trees under `$TMPDIR`, and it reports links only when they are named
  `.git`.
- `.git/config.worktree` is neither read by the check nor denied by the rules (git reads it only when the root config
  sets `extensions.worktreeConfig`, and the root config is denied).

## Bridge jobs (home-server, routed)

`claude-home/jobs/settings.job.json`, `permissions.deny`: after `"Edit(**/.git/modules/**/hooks/**)"` add
`"Edit(**/*/.git)", "Edit(.git/commondir)", "Edit(**/.git/modules/**/commondir)"`. Any git the bridge runs in a job
folder after the job should take `-c core.fsmonitor=false -c core.hooksPath=/dev/null --no-pager`, after the same
read-only check (the script in `JobGitGuard.script` runs as is with `/usr/bin/python3 -I -S -B -c`).

## Reversal

Remove the three rules from `JobStart.fileDenyRules` (and from the exact list in
`testJobSettingsHoldTheSandbox` and `testJobDeniesNestedGitfilesAndCommondir`), and delete
`JobGitGuard.swift` with its five tests. Nothing else reads them.
