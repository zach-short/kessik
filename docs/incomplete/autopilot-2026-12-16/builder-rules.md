# Shared rules for builders, run 2026-12-16 (read once, follow throughout)

A lasting copy: the session scratchpad was wiped by a restart at about 03:55 EST.

## Product goal of this run

The owner wants to run development work entirely from the phone with Kessik: almost no repeated
context, no manual supervision, worker questions answered from the chat, tasks that recover and
report verified completion, and an interface that feels instant and consistent. Judge every choice
by that outcome, not by row count. Quality and correctness first, then token economy, then time.

## Setup

- Before anything else, from your worktree's own directory, run `git branch -m <NAME>` as one plain
  command. If git refuses because the name exists, add `-2`, then `-3`, until it takes. Report it.
- Then run `git merge --ff-only main` as one plain command from your worktree's directory. This
  worktree was made by wk: dependencies and env files are present. Do not install or copy them.
- Reconcile first: before you write code, read the current implementation of your outcome. Older
  rows may already be partly built by later rows. Build only what is missing, and report what you
  found already present with file:line evidence.
- You have about 100 turns. Use focused `-only-testing:` runs while you iterate, run the full suite
  once at the end, and keep turns for the report.

## Boundaries

- Do not edit HANDOFF.md or PASSOFF.md. Only the coordinator writes them.
- Your item file is tracked: append a `## Close-out, 2026-12-16` section (what changed and why, what
  is now fixed, measured baseline and result, questions answered, what is left owed). That and your
  owned files are the only files you write.
- A file you must touch outside "Files it owns" (other than your item file and new test files the
  brief allows): stop and report. Never touch Mac/ (Codex owns it, Mac/Reach included),
  scripts/archive.sh, release or deployment scripts, or ~/.wk files.
- A new test file needs two lines in project.yml (KessikTests excludes and KessikHomeTests includes)
  when it uses Assistant code. If your row does not own project.yml, put tests in an existing test
  file your row owns, or stop and report.
- Never touch the Kessik performance recorder or its inputs and results
  (~/Developer/zach-short/claude-home/scripts/outcomes/ and its data). Never grade your own work for it.
- Commit on your own branch, naming the exact files in both `git add` and `git commit`. No
  Co-Authored-By trailer, no "Generated with" line. Do not merge into main and do not push: the
  coordinator lands after review. If a hook blocks the commit, print the commit commands, run
  `git add -N` on each added file, then `git diff --binary HEAD > <PATCH>`.
- Use git as plain commands from your worktree; never `git -C` on another worktree, never `cd`
  elsewhere. Never retry a denied call: report it. Do not start, stop or restart services outside
  this repo (no bridge or assistant install, no launchd change). Use only disposable examples: no
  real jobs, personal records, external sends, spending, deployments or approval changes.

## Gates

- Gates for a Kessik change: `xcodegen generate`, `scripts/check-public.sh`, the Kessik Home unit
  suite, a build of the `Kessik` scheme, and `git diff --check`, plus any gate your item names.
- Your brief names your simulator lane. Lane 1 (iPhone 17):
  `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`
  Lane 2 (Kessik Gate 2), the derived-data flag must come first:
  `xcodebuild -derivedDataPath /Users/zachshort/Library/Developer/Xcode/DerivedData-kessik-gate2 test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=Kessik Gate 2" -skipPackagePluginValidation -skipMacroValidation`
  Use the same lane form for the Kessik scheme build (`build -scheme Kessik` with the same
  destination).
- Write xcodebuild plainly. A wk hook routes it through a slot; "wk run: waiting for a ... place"
  means it is queued: do not kill, retry or background it, and never add `wk run` yourself. If auto
  mode refuses the hook's rewrite, report it instead of resending in another form. Before each
  xcodebuild, wait for the heavy-build cap as its own separate command:
  `until [ "$(pgrep -x xcodebuild | wc -l)" -lt 2 ]; do sleep 15; done`
- Keep logs under /private/tmp/claude-503/s/342914871781/scratchpad/ with your row number as a
  prefix. They can be lost on a restart: put the numbers that matter in your close-out.

## Evidence (outcome first)

- Give evidence for the user outcome, not only green gates. Measure a baseline on main before you
  change behavior, and set a numeric target after the baseline and before tuning. Keep expected
  answers out of the system under test. Show that a plausible wrong implementation scores worse
  (a mutant the tests catch). Use unseen cases for any claim of generality.
- Optional tuning: at most 6 candidates; stop after 2 consecutive attempts without a verified gain;
  keep about 20% of your effort as the verification reserve. A missed stretch does not block
  acceptance. A floor or ceiling claim needs its premises and calculation, or say "unproven".
- Never weaken, skip or delete an existing test to get green. If a test is wrong, say so and why.

## Budget signal

If you have read more than about 30 files, or you are two thirds through with substantial work
left, stop and make your final output a pass-off: what is done, where you stopped, the file paths
that mattered, and the exact remaining list.

## Report (at most 60 lines)

Branch name; commit hash(es); `git diff --stat main...HEAD`; every added file; each gate command
with its result lines (test counts, pass/fail, exit status); baseline and result numbers with
timings; what was already present before you started; what changed; what is not verified; any
build-level decision with its reversal; any question for the owner (do not guess an owner's call).
