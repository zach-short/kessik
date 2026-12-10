# 55. Run the completion gate inside the sandbox for jobs

*Opened 2026-12-10, out of design row 55 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Default (Opus 5.5); Deep review. Lane A. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 107.**

## Who you are and what to read first

You are the builder of item 55 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `personal-config` at `/Users/zachshort/Developer/zach-short/personal-config` and `claude-home` at `/Users/zachshort/Developer/zach-short/claude-home`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 1 (the evidence bullet on the completion gate), 2.6 (known limits) and 2.9, and the row for design row 55 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, item A5. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/personal-config/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/personal-config/CLAUDE.md`; `/Users/zachshort/Developer/zach-short/claude-home/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/claude-home/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `personal-config` at `/Users/zachshort/Developer/zach-short/personal-config` and `claude-home` at `/Users/zachshort/Developer/zach-short/claude-home`.
- Tier: Default (Opus 5.5); Deep review. Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: none.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: yes. Before the item closes, an independent Deep (Fable 5.2) reviewer reads the diff in its own worktree, read-only. Fix its findings or record in the close-out why one stands.

## The change

Design row 55 says:

> Completion gate inside jobs. When `HOME_AGENT_JOB` is set, the gate hook runs the gate under the same `sandbox-exec` profile as the bridge, so a job cannot run its own code outside the sandbox through the Stop hook.

The design's own gate for the row: personal-config's own tests; a kessik-test job whose Makefile writes outside the worktree is refused.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Review item A5 is settled rule for this work.
- The profile is the same `sandbox-exec` profile the bridge uses (`home-server/bridge/gate.sb`, item 107).
- `HOME_AGENT_JOB` is set through `env` in `claude-home/jobs/settings.job.json`.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `personal-config/templates/hooks/completion-gate.sh`
- `claude-home/hooks/personal-config/completion-gate.sh`
- `claude-home/jobs/settings.job.json`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. In `/Users/zachshort/Developer/zach-short/personal-config`, follow that repository's README and rules for branches and worktrees. Run `wk config show` there; if wk is on, read `~/.claude/reference/wk.md` first.
3. In `/Users/zachshort/Developer/zach-short/claude-home`, follow that repository's README and rules for branches and worktrees. Run `wk config show` there; if wk is on, read `~/.claude/reference/wk.md` first.
4. Read the files you own as they are now, and the design sections above, before you write code.
5. Make the change in "The change", clause by clause, inside the files it owns.
6. Add the tests that the design gate names: personal-config's own tests; a kessik-test job whose Makefile writes outside the worktree is refused. Tests use synthetic data only.
7. Run the gate commands in the hand-back until they are green.
8. Run the live check only in `~/Developer/sandbox/kessik-test`, with the `haiku` model. Never start a job in another repository.
9. Ask for the Deep (Fable 5.2) review of your diff, in its own worktree, read-only. Fix what it finds, or record why a finding stands.
10. Write the close-out and commit, as the hand-back says.

## Rules for this session

- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF.
- Real job tests run only in `~/Developer/sandbox/kessik-test`, with the `haiku` model.
- Never run `sudo`, and never type a password. Anything that needs one is a step for Zach in the close-out.
- Never approve a permission prompt for Zach.
- `personal-config` follows its own README and rules (`/Users/zachshort/Developer/zach-short/personal-config/README.md`).
- `claude-home` follows its own README and rules (`/Users/zachshort/Developer/zach-short/claude-home/README.md`).
- Documents you write follow `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. Code follows the repository's own style.
- Never `git add -A` or `git add .`; stage your own files by name.

## Out of scope

- The other items in lane A (3), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
cd /Users/zachshort/Developer/zach-short/personal-config && bun test && bun run typecheck && bun run lint
cd /Users/zachshort/Developer/zach-short/claude-home && scripts/install.sh --check
```

What Zach should see in the close-out: each gate command and its result; the design gate for the row: personal-config's own tests; a kessik-test job whose Makefile writes outside the worktree is refused; the kessik-test live run: job number, branch, commits and result; the Deep review's findings and what was done with each.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 55`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.
