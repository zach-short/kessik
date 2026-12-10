# 71. Add the "What the assistant can do" page

*Opened 2026-12-10, from design row D20 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane Y. Waits on 60, /Users/zachshort/Developer/home-server/passoff/README.md item 181.**

## Who you are and what to read first

You are the builder of item 71 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.9 (What the assistant can do), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. The close-outs of items 60 (the `ShellRoute`) and 181 (the capabilities verb: row ids, fields, switches).
4. `Kessik/Components/CalmCard.swift`, `ListRow.swift`, `SectionLabel.swift`; `Kessik/Features/Assistant/HealthSheet.swift` (the models line).
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

The honest page: what each capability can do and cannot do, the accounts behind it, the level an action needs, and where the data stays. It opens from the middle status button and from the Tasks source icons. It never claims more than the code allows, because every "can" line is fixed text from the capabilities verb.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.9. At the top: the Kessik mark, the title, and one sentence: "Mail, calendar, messages and facts stay on your Mac mini. Only the local models there read them." Under it one muted line names the models from the `health` verb (primary and router), never an address.
- One `CalmCard` of capability rows. Each row: the capability, one line of what it can do and cannot do, small account capsules at the right (Zach's own names from the `accounts` verb), and a chevron. The detail page lists the accounts, the level of each action, the switch for the proactive parts, and the code or row that sets the limit.
- Capabilities, from the verb of item 181: Mail, Calendar, Facts, Code jobs, Boards and repos, Messages, Inbox clean-up, Photos and files, Payments ("Cannot spend money."), Sign-in ("Cannot sign in for you."). The page shows the lines it receives and does not write its own claims. A row the verb marks as not built yet shows its "Cannot ... yet" line.
- Under the card, a second card "What runs proactively": the brief, suggestions and the profile, each with a switch. A switch off removes that source from the proactive parts only; a question in the chat still works. The switches are stored through the verb.
- There is no connector marketplace and no "Search plugins". A new source is a scoped row of its own.
- `Shell.swift` is added to this item's files for one edit: routing the status button and the Tasks source icons to this page instead of the placeholder of item 60. Nothing else in it changes.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/CapabilitiesView.swift`
- `Kessik/Features/Assistant/AssistantModels.swift`
- `Kessik/App/Shell.swift`

`Shell.swift` is not in the design's list for this row. It is also named by items 60 and 73.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs and confirm the capabilities verb's fields and the switch call.
3. Add the capability model and the calls in `AssistantModels.swift`.
4. Build `CapabilitiesView`: the header sentence, the models line, the capability card, the detail page and the proactive switches.
5. Route the status button and the Tasks source icons to the page in `Shell.swift`.
6. Take screenshots at the default size and AX5: the page, one detail page, the switches, and the page while the mini does not answer.

## Ask before building

Nothing.

## Not in scope, whoever asks

- The capabilities verb (item 181) and the code that honors a switch off in the suggestion and profile verbs.
- A connector marketplace, a Search plugins row, or any new source.
- Any claim that is not a line returned by the verb.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots at the default size and AX5.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Close-out, 2026-12-10

Done when: the gate is green and the status button in Kessik Home opens the page. Model: Sonnet 5.5 (the Mechanical tier). Branch: row-71-build.

What changed and why:

- `Kessik/Features/Assistant/AssistantModels.swift`: the `Assistant.Capabilities`, `Capability`, `Action` and `Level` models for the `capabilities` verb, `Assistant.ProactiveReply`, `Assistant.proactiveParts`, and the two verbs `capabilities` and `proactive-set` in the request allow list. A level decodes as a number (the bridge's level) or a word (the mail loop mode), or null.
- `Kessik/Features/Assistant/CapabilitiesView.swift` (new): the header with the mark, the fixed sentence and a muted line for the two local models (state only: the `health` verb returns ready or down, not model names). One `CalmCard` of capability rows (title, the verb's line as received, account capsules from the verb, chevron). A detail page per row: accounts, level of each action, and the code that sets the limit. The card "What runs proactively" has the three switches, stored through `proactive-set`; the page then shows the value the Mac returned.
- `Kessik/App/Shell.swift`: `ShellRoute.capabilities` and `ShellSheet.capabilities` (Kessik Home only). `ShellRoute.statusButton` is `.capabilities` in Home and still `.connectionDetail` in the public edition.
- `KessikTests/EditionTests.swift` and `KessikTests/AssistantTests.swift`: the route test follows the new route (Home and public branches), and one new decode test covers the verb reply.

Finding 1 of item 181: the levels are labeled advisory. Each action reads "Level N, as the bridge reports it", and a footnote on the page and on each detail page says the levels are advisory and the bridge decides each action. When the verb reports `policy` other than `export`, a notice says the levels show the fallback.

What is now fixed: every "can" line is shown as the verb sends it. The page writes no claim of its own, except the labels above and the fixed header sentence (which is also shown before the verb answers).

Gates: `xcodebuild test -scheme Kessik` exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; `xcodebuild build -scheme 'Kessik Home'` exit 0; `scripts/check-public.sh` clean.

Still owed:

- Screenshots at the default size and AX5 (page, one detail page, switches, the page while the mini does not answer). Not taken in this run.
- The Tasks source icons do not exist yet (item 66). When they land, route them through `ShellRoute.statusButton`.
- The connection sentence is kept in Home (coordinator answer): the page shows it at the top, always, in the status tint, from the same `ConnectionState`. When the Mac is not reachable it carries the old sheet's action, "Open Sessions".
- The detail page has no per-capability switch: the verb does not say which capability each proactive part reads, so the switches live in the one card.

Sign-off, 2026-12-10: builder Sonnet 5.5, auditor Opus 5.5 (separate worktree), branch row-71-build, relay passes 0, fix rounds 0. Edits outside the file list allowed by the board runner: EditionTests.swift (needed) and AssistantTests.swift (new tests). Fixed after the audit: fallback wording (1), out-of-order proactive replies (3), per-action level decode (4), a name in a comment (6). Open: policy reads export even when the export failed to parse, a home-server fix (181 finding 2); the models line shows state, not names, because health returns booleans; AssistantLink has no reply size cap for any verb; screenshots at the default size and AX5 not taken; Tasks source icons wait on item 66 (all open).
