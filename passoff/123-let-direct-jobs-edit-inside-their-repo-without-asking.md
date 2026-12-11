# 123. Let direct jobs edit inside their repo without asking

*Opened 2026-12-10, from the owner, after proof P13 of item 111: job 6 stopped to ask before `printf 'hello from a job\n' >> README.md` in its own sandbox repo. The owner's words: "it shouldnt [need] my permission to make an edit like this".*

**Model: Default (Opus 5.5); Deep review. Lane BQ. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 123 on the Kessik board (`PASSOFF.md`). Read, in order: `passoff/111-start-the-app-s-direct-jobs-in-the-asking.md`, `passoff/112-start-the-app-s-direct-jobs-without-the-user.md` (proof P7) and `passoff/121-run-the-completion-gate-and-guard-hooks-in-direct-jobs.md`, then `Kessik/Features/Assistant/JobStart.swift`, then the claude-home job template `/Users/zachshort/Developer/zach-short/claude-home/jobs/settings.job.json` (read only; the bridge jobs' sandbox, a model to copy), then the Claude Code docs on permission modes and the sandbox (Context7 if present, otherwise the docs site): `acceptEdits`, `sandbox.enabled`, `autoAllowBashIfSandboxed`, `sandbox.filesystem`, `sandbox.network`.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. No sudo; never type a password.

## Why this exists

The owner wants jobs to do ordinary work alone: an edit or a build step inside the job's own repo is not a decision. Item 111 removed auto mode (a classifier that approves) and item 112 removed the user allow list (push and release), so today every Bash command and every edit asks. The safe way to stop the asking is a boundary, not a broader allow list: the job runs in the Claude Code sandbox, writes only inside its repo, has no network, and its sandboxed Bash runs without a prompt. Publishing stays gated: push, release and sudo stay denied, and they need the owner or, later, a promoted class (the item 109 rows).

## What is fixed

- Direct jobs start with `--permission-mode acceptEdits`, so the Edit and Write tools inside the working folder do not ask. Not `auto`, not `bypassPermissions`, not `dontAsk`.
- The job settings JSON turns the sandbox on with `failIfUnavailable: true`, `allowUnsandboxedCommands: false`, `autoAllowBashIfSandboxed: true`, network off (no allowed domains, strict allowlist), and file writes limited to the job's working folder (plus the temporary folder Claude Code needs). Prove the path form for a `--settings` file; item 120 found the documentation does not state it.
- Reads of `~/.ssh`, `~/Library` and the library folder are denied, as in the bridge template.
- The deny rules of item 112 (push, release, sudo) and the hooks of items 111 and 121 stay. `disableAutoMode` stays.
- A command that the sandbox cannot run (it needs the network, or writes outside the repo) still asks. That is correct: it is a real decision.
- Note: a job that must fetch dependencies or run a networked build will ask. Say in the close-out which common commands that affects (for example `npm install`, `xcodebuild` package resolution), and do not open the network to fix it.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Proof first, before code, in `~/Developer/sandbox/kessik-test` with `--model haiku`, with a scratch settings file under the session scratchpad: an interactive job is needed to see prompts, so start it in a tmux session of your own named `p123-<n>` with the exact arguments the new code will build, send it one task through `tmux send-keys` that appends a line to README.md with Bash and edits a second file with the Edit tool, then read the pane. Record: no prompt for either; `curl https://example.com` is refused or asks; a write to `~/p123-outside.txt` is refused or asks; `git push` is denied. Kill only your own `p123-*` sessions when done. Never push.
3. If the sandbox does not run on this Mac, or the path form cannot be proven, stop and report.
4. Change `claudeArguments` and `settings(jobID:)`; update the tests (argument order, the sandbox block, the mode).
5. Write the proof record in the close-out.

## Ask before building

None. The owner decided that in-repo edits should not ask.

## Not in scope, whoever asks

- Bridge jobs and the claude-home template (their own rows). Answering prompts from the phone (item 113). Learned autonomy (items 115 to 119 and home-server 205 to 211). Opening the network.

## Files it owns

Kessik/Features/Assistant/JobStart.swift, KessikTests/AssistantTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Then an independent Deep (Fable 5.2) review of the sandbox settings and the proof. The owner checks on the phone: the next small job finishes with no prompt. Append a `## Close-out, <date>` section to this file.

## Owner direction, 2026-12-10 (later the same evening): auto mode

The owner's words: "all tasks should be started in automode". This replaces the mode part of this item and reverses the mode half of item 111:

- Direct jobs start with `--permission-mode auto`, and the settings JSON no longer holds `disableAutoMode`. The auto mode classifier decides each action; the owner accepts that.
- Keep everything else that bounds a job: `--setting-sources project,local` (item 112, so the user allow list for push and release does not apply), the deny rules for push, release and sudo, and the hooks of items 111 and 121.
- The sandbox block stays in scope as a second boundary, if the proof shows it works with auto mode; if it blocks ordinary work that auto mode allows, report it and leave the sandbox out.
- Proof: the same tmux proof in `kessik-test`, now with auto mode: the README append and the Edit run with no prompt; `git push` is still refused.
- Bridge jobs (the claude-home template has `disableAutoMode: disable`, and the bridge checks the template) are not in this item: the board session writes a home-server row for them.

## Board decisions, 2026-12-11 (on the Deep review of ff82397)

The Deep review was blocking (B1: the Stop completion gate runs a job-written `gateCommand` outside the sandbox; B2: the home folder outside ~/Library was readable with no prompt). The board session decided both on the owner's behalf, by the owner vision and the privacy ranking: B1 removes the Stop gate hook from direct jobs (the job runs its gate in the sandbox); B2 closes the home folder (deny `~/` with the job folder re-opened, or an explicit list). WebFetch and WebSearch are denied for direct jobs. Reversal: each is one edit in `JobStart.swift`.

Follow-up owed (a new row after this lands): toolchain reads (`~/Library/Developer`, the SwiftPM caches), repo-local build output (`xcodebuild -derivedDataPath .build/DerivedData`), and the registry domains (`registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`), each with a proof run. No `github.com` until credentials are closed; the starter runs `git fetch` before the job starts.
