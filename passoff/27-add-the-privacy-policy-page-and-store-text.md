# 27. Add the privacy policy page and store text drafts

> **Claimed `IN FLIGHT` 2026-12-10.**

*Opened 2026-12-10, out of design row 27 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Mechanical (Sonnet 5.5). Lane I. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 27 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 8.4 and 8.7 (step 6), and the row for design row 27 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, for context. No review item is specific to this row. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/kessik/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/kessik/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `kessik` at `/Users/zachshort/Developer/zach-short/kessik`.
- Tier: Mechanical (Sonnet 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: none.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: no.

## The change

Design row 27 says:

> Privacy policy page and store text drafts in `site/` (8.4). Board row.

The design's own gate for the row: `npm run build` in `site/`.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- The page says what is true today: Kessik sends nothing to the developer or partners (design 8.4). It names no analytics or crash reporting, because there is none.
- Deploying the site is Zach's step 6 (`./scripts/kessik deploy`). Do not deploy.
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `site/src/pages/privacy.astro`
- `design/store/`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-27 -b item-27 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 27`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: `npm run build` in `site/`. Tests use synthetic data only.
6. Run the gate commands in the hand-back until they are green.
7. Write the close-out and commit, as the hand-back says.

## Rules for this session

- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF.
- Real job tests run only in `~/Developer/sandbox/kessik-test`, with the `haiku` model.
- Never run `sudo`, and never type a password. Anything that needs one is a step for Zach in the close-out.
- Never approve a permission prompt for Zach.
- Kessik gate: `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`. It is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (xcodebuild then exits 65). Any other failure is red.
- Documents you write follow `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. Code follows the repository's own style.
- Never `git add -A` or `git add .`; stage your own files by name.

## Out of scope

- Every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
cd site && npm run build
```

What Zach should see in the close-out: each gate command and its result; the design gate for the row: `npm run build` in `site/`.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 27`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Done when: `npm run build` in `site/` is green (6 pages built). Model: Sonnet 5.5. Branch: `row-27-build`.

What changed and why:
- `site/src/pages/privacy.astro`: the page already existed. I checked each claim against the code and rewrote it. The developer's name is gone. The effective date is December 10, 2026. It now says that Keychain items are this-device-only and that iOS can keep them after the app is deleted. It adds the clipboard, dictation, Preview a port, Open Claude, files and photos, Kessik Remote (loopback only, over SSH) and the no-crash-reporting statement.
- `design/store/text.md` (new): drafts of subtitle, promotional text, description, keywords, release notes, URLs, the App Privacy answer, the encryption question and App Review notes.

What is now fixed: the page claims no data collection, no analytics and no crash reporting, which holds while the code sends nothing to the developer.

Still owed (Zach): deploy the page, enter its URL (design 8.7 step 6); decide the keyword trademark question, France and the encryption answer, and the demo mode (row 26); confirm the effective date. `terms.astro` still names the developer in full; it is outside this item's files.

Sign-off, 2026-12-10: built by Sonnet 5.5 on branch row-27-build. Not audited: Mechanical, no trigger. Orchestrator decision: trademark keywords removed (reversal: restore them). Open for Zach: effective date, host removal claim, crash reporting, demo note, encryption answer. terms.astro still names the developer (outside this row).
