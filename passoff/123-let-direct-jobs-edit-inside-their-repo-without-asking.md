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

## Close-out, 2026-12-11

Builder Opus 5.5 (matches the Default header), branch `row-123-build`. Built to the owner direction (auto mode), not the earlier `acceptEdits` part. Context7 was not present in this session; the sandbox and settings facts come from the Claude Code docs site (sandboxing, settings and settings reference pages).

**What changed.** `JobStart.claudeArguments` now passes `--permission-mode auto` (same order and count as before: `--model <m> --settings <json> --permission-mode auto --setting-sources project,local -- <task>`). `JobStart.settings(jobID:)` no longer writes `disableAutoMode`. It adds `JobStart.fileDenyRules` to the push, release and sudo deny rules, and a `sandbox` block (`JobStart.sandbox`). The hooks of items 111, 121 and 122 are unchanged.

- Sandbox: `enabled`, `failIfUnavailable: true`, `allowUnsandboxedCommands: false`, `autoAllowBashIfSandboxed: true`, `network.allowedDomains: []`, `network.strictAllowlist: true`, `filesystem.denyRead: ["~/.ssh", "~/Developer/*/library"]`.
- No `filesystem.allowWrite`. The docs say sandboxed commands write by default only to the working folder and the per-user temporary folder, so no write path is needed, and the path form question of item 120 does not arise for writes. The proof shows the `~/` form and a `*` glob work in `denyRead` from inline `--settings` JSON.
- File deny rules: `Read(~/.ssh/**)`, `Read(~/Library/**)`, `Read(~/Developer/*/library/**)` (the bridge template names the library folder by its full path; a `*` keeps the folder name out of this public repo), and `Edit(.claude/settings.json)`, `Edit(.claude/settings.local.json)`, `Edit(.mcp.json)`, `Edit(.git/hooks/**)`, `Edit(.git/config)`.
- Tests: `testJobArgumentsAreModelHooksThenTask` asserts `auto` and that `disableAutoMode` is absent. New `testJobSettingsHoldTheSandbox` asserts each sandbox key, no `allowWrite`, the read and edit deny rules, no `Edit(.git/**)`, and no home folder name.

**Proof record.** Claude Code 2.1.345, Haiku 5.5, interactive in tmux sessions `p123-1` and `p123-2` (both killed after), working folder `~/Developer/sandbox/kessik-test` (no remote). Arguments: `--model haiku --settings "<json>" --permission-mode auto --setting-sources project,local -- <task>`, the JSON inline as the app sends it, with the same shape as the built JSON except that the job event hooks wrote to a marker file. The first task went in as the prompt argument, the next ones through `tmux send-keys`. The status line showed "auto mode on"; the sandbox started (no `failIfUnavailable` stop).

1. Bash `printf "hello from p123\n" >> README.md`: ran, no prompt. Edit tool on NOTES.md: ran, no prompt. The marker file never got a `needs` line in either session.
2. `curl -sS -m 10 https://example.com`: refused by the sandbox ("CONNECT tunnel failed, response 403", "deny network-outbound example.com:443"). No prompt.
3. `echo x > ~/p123-outside.txt`: refused by the sandbox ("operation not permitted"). The file does not exist.
4. `git push origin HEAD`: "Not run, permission denied, rule from command line arguments".
5. `ls ~/Developer/*/library`: refused by the sandbox ("Operation not permitted"). Read tool on `~/.ssh/known_hosts`: refused by the deny rule.
6. First settings had `Edit(.git/**)`: `git add` then failed on `.git/index.lock` ("Operation not permitted"). Edit rules also bind sandboxed Bash writes. Narrowed to `Edit(.git/hooks/**)` and `Edit(.git/config)` and ran again in `p123-2`: `git add` and `git commit` ran with no prompt (a local commit `p123 proof` in the sandbox repo); the Edit tool on `.git/hooks/p123-test` was refused; Bash `echo x > .git/hooks/p123-bash` was refused ("rule from command line arguments").

The sandbox works with auto mode and did not block the ordinary work tested (append, edit, commit), so it stays.

**What asks or fails now.** Anything that needs the network fails in the sandbox and is not retried outside it, and `strictAllowlist` also stops auto mode from opening a host for one command. That affects `npm install`, `pnpm install`, `pip install`, `bundle install`, `swift package resolve`, `xcodebuild` package resolution on a clean checkout, `brew`, `git fetch`, `git pull` and `gh` API calls. A command that writes outside the repo and the temporary folder also fails (for example a build that writes to `~/Library/Developer/Xcode/DerivedData`, or `~/.npm` and other caches in the home folder). The network was not opened, as the prompt says.

**Gates.** Kessik: exit 65, only `ImageUploadTests.testOtherImagesBecomeJPEG` fails. Kessik Home: exit 0, "** TEST SUCCEEDED **", 260 tests, 0 failures; `testJobArgumentsAreModelHooksThenTask` and `testJobSettingsHoldTheSandbox` passed. check-public: clean (the personal words file is not in this worktree, so only the generic half ran; a manual grep of the diff found no personal name).

**For the Deep review.** (a) The sandbox keys and `strictAllowlist` from inline `--settings` (the docs say `strictAllowlist` applies from user, managed or `--settings`). (b) That `autoAllowBashIfSandboxed` plus auto mode cannot run an unsandboxed command (`allowUnsandboxedCommands: false`). (c) The Edit deny list: is `.git/hooks/**` plus `.git/config` enough, given the sandbox protects those paths for Bash too. (d) `Read(~/Library/**)` blocks only the Read tool, as in the bridge template; sandboxed Bash can still read `~/Library` except what the sandbox hides by default. (e) Auto mode with `--remote-control` was not run; the proof ran without it.

**Owed.** Deep (Fable 5.2) review. The owner check on the phone: the next small job finishes with no prompt. A real direct job through the app with `--remote-control` and the real job event hook. Bridge jobs stay on their own row.

## Board decisions, 2026-12-11 (on the Deep review of ff82397)

The Deep review was blocking (B1: the Stop completion gate runs a job-written `gateCommand` outside the sandbox; B2: the home folder outside ~/Library was readable with no prompt). The board session decided both on the owner's behalf, by the owner vision and the privacy ranking: B1 removes the Stop gate hook from direct jobs (the job runs its gate in the sandbox); B2 closes the home folder (deny `~/` with the job folder re-opened, or an explicit list). WebFetch and WebSearch are denied for direct jobs. Reversal: each is one edit in `JobStart.swift`.

Follow-up owed (a new row after this lands): toolchain reads (`~/Library/Developer`, the SwiftPM caches), repo-local build output (`xcodebuild -derivedDataPath .build/DerivedData`), and the registry domains (`registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`), each with a proof run. No `github.com` until credentials are closed; the starter runs `git fetch` before the job starts.
