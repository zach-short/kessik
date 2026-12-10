# 4. Add the Zach-owned policy, preferences, recipes and approval key files to the library

> **Claimed `IN FLIGHT` 2026-12-10.**

*Opened 2026-12-10, out of design row 4 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Light (Haiku 5.5). Lane B. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 4 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `library` at `/Users/zachshort/Developer/zach-short/library`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 2.5, 2.7, 3 and 1 (the evidence bullet on projects.md:71), and the row for design row 4 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, items A4, A6 and A7. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/library/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/library/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `library` at `/Users/zachshort/Developer/zach-short/library`.
- Tier: Light (Haiku 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: none.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: no.

## The change

Design row 4 says:

> Zach-owned policy, preferences, recipes and approval key files. Add `agent-policy.json` with the table of 2.7 and every `auto` switch false, an empty `preferences-shareable.md`, an empty `job-recipes.json`, an empty `approval-keys.txt`, README lines for each, and fix projects.md:71 (home-server is git).

The design's own gate for the row: `python3 -m json.tool` on both JSON files; README names each file.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Review items A4, A6 and A7 are settled rules for this work.
- `agent-policy.json` holds the kind table of design 2.7 for the tiers own, shared and team, and `{"auto": {"start": false, "answers": false, "schedules": false}}`. Every `auto` switch is false.
- `permissions/policy.json` stays the allow-rule file. Do not merge the two (design section 1, first evidence bullet).
- The library holds no secrets (library README). `approval-keys.txt` starts empty; Kessik writes the public key later (item 11).
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `library/agent-policy.json`
- `library/preferences-shareable.md`
- `library/job-recipes.json`
- `library/approval-keys.txt`
- `library/README.md`
- `library/projects.md`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. In `/Users/zachshort/Developer/zach-short/library`, follow that repository's README and rules for branches and worktrees. Run `wk config show` there; if wk is on, read `~/.claude/reference/wk.md` first.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: `python3 -m json.tool` on both JSON files; README names each file. Tests use synthetic data only.
6. Run the gate commands in the hand-back until they are green.
7. Write the close-out and commit, as the hand-back says.

## Rules for this session

- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF.
- Real job tests run only in `~/Developer/sandbox/kessik-test`, with the `haiku` model.
- Never run `sudo`, and never type a password. Anything that needs one is a step for Zach in the close-out.
- Never approve a permission prompt for Zach.
- `library` follows its own README and rules (`/Users/zachshort/Developer/zach-short/library/README.md`).
- Documents you write follow `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. Code follows the repository's own style.
- Never `git add -A` or `git add .`; stage your own files by name.

## Out of scope

- Every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
cd /Users/zachshort/Developer/zach-short/library && python3 -m json.tool agent-policy.json
cd /Users/zachshort/Developer/zach-short/library && python3 -m json.tool job-recipes.json
cd /Users/zachshort/Developer/zach-short/library && grep -c -e agent-policy.json -e preferences-shareable.md -e job-recipes.json -e approval-keys.txt README.md
```

What Zach should see in the close-out: each gate command and its result; the design gate for the row: `python3 -m json.tool` on both JSON files; README names each file.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 4`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Built by Haiku 5.5 (Light) on branch `row-4-build` in a worktree of the library; landed on the library `main` at b06eb65 by fast-forward and pushed to `origin`. Not audited: Light, no trigger (6 files, 4 new, no number claimed). The orchestrator checked that `agent-policy.json` has `auto.start`, `auto.answers` and `auto.schedules` all false.

- New files: `agent-policy.json` (the 14 kinds of design 2.7 with own, shared, team and floor levels; every auto switch false), `preferences-shareable.md` (empty), `job-recipes.json` (`{"recipes": []}`), `approval-keys.txt` (empty).
- `README.md` names each new file. `projects.md:71` now says home-server is git.
- Left owed: Zach reads `agent-policy.json` before any switch turns on. The builder read design sections 2.5 and 1 only by reference.
