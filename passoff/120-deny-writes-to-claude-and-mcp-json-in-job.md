# 120. Deny writes to .claude and .mcp.json in job clones in the job settings template

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Light (Haiku 5.5). Lane BN. Waits on nothing; it must land before home-server item 208.**

## Who you are and what to read first

You are the builder of item 120 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-I of the scope. The work is in the claude-home repository at `/Users/zachshort/Developer/zach-short/claude-home`, in its own worktree. Tier: Light (Haiku 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/answer-jobs-from-chat-2026-12-10.md`, section 11 ("Job-written settings").
3. `/Users/zachshort/Developer/zach-short/claude-home/jobs/settings.job.json` and `/Users/zachshort/Developer/zach-short/claude-home/README.md`.
4. `/Users/zachshort/Developer/home-server/bridge/start.py`, `check_template` and `_check_template_keys` (near lines 431 to 500 on 2026-12-10), read only.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes.
- Public repository: no personal names and no private data. Say "the owner".
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- No sudo. Never type a password. A step that needs root is a command the owner runs; print it, do not run it.
- Email, calendar, messages, facts and uploaded files stay on the mini and go only to local models.
- Money never becomes autonomous. Passwords and sudo go only through the narrow paths (owner answer Q-A): named root commands through the root broker, a password manager hand-off the owner approves per item on the phone, scoped tokens per service. No general password or sudo power.
- Stakes: the paid projects are listed in the "Stakes" section of `~/Developer/zach-short/library/projects.md`; every other project is a passion project, and a project not on the list counts as paid. Do not copy project names from that list into a public file.
- Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

A script that a learned build or test class runs can write `.claude/settings.json`, `.claude/settings.local.json` or `.mcp.json` in the clone. A committed settings file reaches the next clone after a land, and hooks from a settings file run outside the sandbox. Denying those writes in the template closes that path. Home-server item 208 will refuse a template without it.

## What is fixed

Read these before changing anything; do not reopen them.

- The work happens in `claude-home` at `/Users/zachshort/Developer/zach-short/claude-home`, in its own worktree.
- Add `sandbox.filesystem.denyWrite` entries for the clone's `.claude` folder and `.mcp.json`. Check the path form for a path relative to the job's working folder in the current Claude Code sandbox docs with Context7; if Context7 is not present, say so and read the docs in the installed package.
- `check_template` already accepts `denyWrite` as a list of strings (`start.py` near line 481), so this change does not break job starts today.
- Change nothing else in the template.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Add the two `denyWrite` entries.
3. Run the template check from home-server, read only (Hand back).
4. Commit on a branch in claude-home. Do not push: the bridge reads the template from claude-home's pushed main, and the board session lands it.

## Ask before building

None.

## Not in scope, whoever asks

- Any other template key.
- Any home-server file, and `bridge/start.py` (home-server item 208 requires the entries).

## Files it owns

claude-home/jobs/settings.job.json

## Hand back

```sh
python3 -m json.tool /Users/zachshort/Developer/zach-short/claude-home/jobs/settings.job.json >/dev/null
cd /Users/zachshort/Developer/home-server && python3 -c "import json, bridge.start as s; s.check_template(json.load(open('<your claude-home worktree>/jobs/settings.job.json'))); print('template ok')"
```
Green: no output from the first command; `template ok` from the second.

What the owner should see: Nothing visible. A job can no longer write its own settings files.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.

## Held, 2026-12-10

Built by Haiku 5.5 on claude-home branch `row-120-build` (e6c0888, worktree `/Users/zachshort/Developer/zach-short/claude-home-row-120-build`, not merged): `"denyWrite": [".claude", ".mcp.json"]` under `sandbox.filesystem`.

Held because the path form is not proven. The sandbox documentation says a relative `sandbox.filesystem` path resolves against the root of the settings file that declares it (the project root for project settings, `~/.claude` for user settings). It does not say what the root is for a file passed with `--settings`, which is how the bridge loads this template. If that root is the template's folder, the two entries deny the wrong paths and the job can still write its clone's `.claude` folder from Bash. That failure is silent, so the row goes up one tier, to Mechanical, and needs an empirical proof: start a sandboxed `claude -p` job with this template through `--settings` in a scratch clone, try a Bash write to `.claude/x` and to `.mcp.json`, and show both are refused. If relative paths do not resolve to the clone, use the form that does (for example an absolute path the bridge writes into the template at start, which is a bridge change and a new home-server row).

The template already denies `Edit(.claude/settings.json)`, `Edit(.claude/settings.local.json)` and `Edit(.mcp.json)` as permission rules, which resolve against the working folder; those cover the Edit and Write tools.

Found on the way and fixed by the board session: the template lacked `Edit(~/.gitconfig)`, which `bridge/start.py` requires since home-server item 174, so the bridge refused every job start. claude-home 4101977 (pushed) adds `Edit(~/.gitconfig)` and `Edit(~/.config/git/**)`; `check_template` now passes.
