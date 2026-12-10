# 57. Allow Context7 in the job settings template

*Opened 2026-12-10, from Zach's answers to the open decisions of the overnight report (`/Users/zachshort/Developer/zach-short/kessik/docs/design/overnight-report-2026-12-10.md`, section 5, "Answers, 2026-12-10 12:00 EST").*

**Model: Mechanical (Sonnet 5.5); Deep review. Lane R. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 57 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. Read the files named under "What is fixed" before you change anything.

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- No model ever approves a permission prompt.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

Jobs get no MCP tools today. Zach chose decision 15: allow the Context7 docs lookup in jobs, and keep every other MCP tool denied. Context7 only reads public library documentation, and a job that writes code against a library needs current docs.

## What is fixed

- The template is `/Users/zachshort/Developer/zach-short/claude-home/jobs/settings.job.json`. Its deny list ends with `"mcp__*"` (around line 19), which denies every MCP tool. A deny rule beats any allow, so an allow for Context7 alone does nothing while `mcp__*` is in the deny list.
- The Context7 tools are named `mcp__context7__resolve-library-id` and `mcp__context7__query-docs` in Zach's setup; check the exact server name in `~/.claude.json` or `claude mcp list` before you write the rules.
- Every other MCP server stays denied, Supabase included.

## Do these, in order

1. Find the exact Context7 server name and tool names.
2. Replace the single `mcp__*` deny with denies that name every other configured MCP server (`mcp__<server>__*` for each), and add allows for the two Context7 tools. A new MCP server that Zach adds later is then not denied by default: say this in the close-out, and add a line to the preamble that jobs use Context7 only.
3. If Claude Code supports a deny pattern that excludes one server, use that instead of the list, and cite the docs page.
4. Check the JSON parses, and run a test job in `~/Developer/sandbox/kessik-test` with haiku that calls Context7 once and tries one Supabase read tool. The first must work, the second must be refused.

## Ask before building

Nothing. Zach answered: Context7 only.

## Not in scope, whoever asks

Any other MCP tool. The job preamble beyond one line about Context7.

## Hand back

```sh
python3 -m json.tool /Users/zachshort/Developer/zach-short/claude-home/jobs/settings.job.json >/dev/null
```
Plus the test job result in the close-out.

Hand back: append a `## Close-out, <date>` section to this file (what changed and why, what is now fixed, what is left). Commit only your own files, by name.

## Held, 2026-12-10

Built on claude-home branch `row-57-build` (37306dc, worktree `/Users/zachshort/Developer/zach-short/claude-home-row-57-build`, not merged). Deep audit (Fable 5.2, worktree `claude-home-row-57-audit`): blocking.

- B1: `bridge/start.py` `check_template` requires `mcp__*` in the deny list and refuses any allow rule, so this template makes every job start fail. The bridge reads the template from pushed `origin/main`, so the build must not land before the bridge change.
- B2: the build replaces deny-by-default with a deny list. A server not on the list gets a prompt, and an allow from another scope can let it run.

The fix is home-server item 193 (`/Users/zachshort/Developer/home-server/passoff/README.md` item 193): the bridge starts jobs with `--strict-mcp-config` and one pinned `context7` server, and the template check accepts exactly the two Context7 allow rules.

Left for this item after 193 lands:
- N2: the preamble line must match the final rule.
- N3: if Context7 is installed as a plugin, its tools are named `mcp__plugin_<plugin>_context7__*`, and `mcp__plugin_*` denies them.
- N4: the close-out must say how a new MCP server is handled.
- The test job: one call to `mcp__context7__query-docs` must work, and one Supabase read tool must be refused.
