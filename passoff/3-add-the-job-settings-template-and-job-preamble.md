# 3. Add the job settings template and job preamble to claude-home

> **Claimed `IN FLIGHT` 2026-12-10.**

*Opened 2026-12-10, out of design row 3 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Mechanical (Sonnet 5.5); Deep review. Lane A. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 3 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `claude-home` at `/Users/zachshort/Developer/zach-short/claude-home`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 2.6, 2.3 (facts from the docs), 3 and 10, and the row for design row 3 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, items A5 and B5. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/claude-home/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/claude-home/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `claude-home` at `/Users/zachshort/Developer/zach-short/claude-home`.
- Tier: Mechanical (Sonnet 5.5); Deep review. Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: none.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: yes. Before the item closes, an independent Deep (Fable 5.2) reviewer reads the diff in its own worktree, read-only. Fix its findings or record in the close-out why one stands.

## The change

Design row 3 says:

> Job settings template and preamble (A5, B5). Add `jobs/settings.job.json` and `reference/job-preamble.md` as in 2.6, and a "What goes where" line in the README.

The design's own gate for the row: `python3 -m json.tool jobs/settings.job.json`, `scripts/install.sh --check`, proof P5 after row 6.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Review items A5 and B5 are settled rules for this work.
- Copy the template and the preamble exactly as design section 2.6 gives them. `{N}` and `{BRIDGE}` stay as placeholders: the bridge fills them (home-server item 106).
- The bridge reads both files from the pushed `origin/main` of claude-home, never from the working tree, so the change is live only after it is pushed.
- Proof P5 (design 2.3) needs the start verb of home-server item 106. If 106 is not DONE yet, record P5 as owed in the close-out; do not fake it.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `claude-home/jobs/settings.job.json`
- `claude-home/reference/job-preamble.md`
- `claude-home/README.md`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. In `/Users/zachshort/Developer/zach-short/claude-home`, follow that repository's README and rules for branches and worktrees. Run `wk config show` there; if wk is on, read `~/.claude/reference/wk.md` first.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: `python3 -m json.tool jobs/settings.job.json`, `scripts/install.sh --check`, proof P5 after row 6. Tests use synthetic data only.
6. Run the gate commands in the hand-back until they are green.
7. Ask for the Deep (Fable 5.2) review of your diff, in its own worktree, read-only. Fix what it finds, or record why a finding stands.
8. Write the close-out and commit, as the hand-back says.

## Rules for this session

- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF.
- Real job tests run only in `~/Developer/sandbox/kessik-test`, with the `haiku` model.
- Never run `sudo`, and never type a password. Anything that needs one is a step for Zach in the close-out.
- Never approve a permission prompt for Zach.
- `claude-home` follows its own README and rules (`/Users/zachshort/Developer/zach-short/claude-home/README.md`).
- Documents you write follow `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. Code follows the repository's own style.
- Never `git add -A` or `git add .`; stage your own files by name.

## Out of scope

- The other items in lane A (55), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
cd /Users/zachshort/Developer/zach-short/claude-home && python3 -m json.tool jobs/settings.job.json
cd /Users/zachshort/Developer/zach-short/claude-home && scripts/install.sh --check
```

What Zach should see in the close-out: each gate command and its result; the design gate for the row: `python3 -m json.tool jobs/settings.job.json`, `scripts/install.sh --check`, proof P5 after row 6; the Deep review's findings and what was done with each.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 3`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Built by Sonnet 5.5 (Mechanical) on branch `row-3-build` in a worktree of claude-home. Deep review by Fable 5.2: round 1 BLOCKING (3): jobs started in auto mode, an empty network allowlist prompted instead of refusing, and the sandbox failed open. All three were faults in design 2.6, copied correctly; design section 11 records the change. Fix round 1 (dad6a35) added `defaultMode: default`, `disableAutoMode: disable`, `strictAllowlist: true`, `failIfUnavailable: true`, `autoAllowBashIfSandboxed: false`, `disableAllHooks: false`, deny rules for `mcp__*`, settings files and edits under `~/.ssh`, `~/Library` and the library, and a SessionEnd timeout. Fresh Fable 5.2 re-audit: no blocking findings. Landed on claude-home `main` with `git merge --no-ff` at e9bc3c7 and pushed; `python3 -m json.tool` and `scripts/install.sh --check` pass on main.

- New files: `jobs/settings.job.json`, `reference/job-preamble.md`. README names them.
- Open, non-blocking: (1) the relative `Edit(.claude/settings.local.json)` deny misses the main checkout's copy, which a worktree session uses; the bridge adds a per-job absolute deny (item 106 note). (2) `mcp__*` removes every MCP read tool, including the Supabase read tools and Context7: Zach confirms that jobs need none. (3) `Edit(~/Library/**)` means Kessik jobs need `-derivedDataPath` inside the worktree. (4) Cosmetic: design 11 cites sandboxing.md:657 for `strictAllowlist` (it is :655); README omits the permission mode.
- Owed: proof P5 after home-server item 106. Zach chooses `autoAllowBashIfSandboxed` (false now: each Bash command asks him).
