# 65. Add suggestion cards with Hide and Start

*Opened 2026-12-10, from design row D7 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Default (Opus 5.5); Deep review of Start. Lane W. Waits on 64, /Users/zachshort/Developer/home-server/passoff/README.md item 176, 34.**

## Who you are and what to read first

You are the builder of item 65 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.3 (suggestion cards and the Start table), section 5.3.0, section 6 (privacy notes), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/Features/Assistant/ChatView.swift`, `AssistantModels.swift`, `JobCardView.swift` (or `HandoffCardView.swift`) and the reference card code of row 34.
4. The close-outs of items 64, 176 (the suggestion verb), and row 34.
5. `/Users/zachshort/Developer/home-server/bridge/kinds.py` and `/Users/zachshort/Developer/home-server/agent/assistant/cleanroom.py` lines 3 to 7 (read only): why mail text never becomes task text.
6. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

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

Suggestion cards ("Where I can start") are the proactive part: an icon, a title, one line that says why, and two buttons, Hide and Start. They come from boards, finished jobs, repo state, mail and calendar. Start must keep the taint rules: a sender must never be able to start work. A bug here passes every visual check and still lets mail start a job, so the Start path gets a Deep review.

## What is fixed

Read these before changing anything. Do not relitigate them.

- A card is a `CalmCard` with an icon well, a title, one muted line, and two buttons: Hide (plain) and Start (the one filled button). Section 5.3.
- What Start does depends on the source (section 5.3): a board row (row 132 export) shows a reference card (rows 33 and 34) that starts `/delegate <row>` after Zach's tap; the bridge resolves the task from the board by number and no model writes task text. A finished job (diff waits, gate failed) opens the job card with Review or Reply. Mail or calendar opens a new topic in the chat with the source attached; that topic is tainted, so the local model can answer, summarize or start a draft, and it cannot propose a job. A repo state (a stale branch, an open PR) shows a reference card for the matching recipe.
- A mail or calendar suggestion never calls `propose_handoff`, never makes a reference card and never calls the card verbs. The one exception, the trusted-sender path of item 163 (HELD), is not built here.
- Hide removes the card and records "hidden" with the source kind. After three hides of one kind, the card says "Show fewer like this?" with Yes and No. Hide feedback is a count per source kind, never sender text.
- Up to three cards on the home screen and all in Tasks (item 66), per answer 2 and design 5.3. Suggestions refresh when the app opens and at digest time, with no new push notifications beyond job events (answer 2).
- A tap on a card opens the task sheet (item 72) once it exists. Until then Start does what the table says. The detail sheet and the Why hide this reasons are item 72.
- Each suggestion record carries its source kind and its taint from the server (item 176). The phone trusts the server record for the taint, and still does not trust a record whose taint field is missing: treat a missing field as tainted.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/SuggestionCard.swift`
- `Kessik/Features/Assistant/ChatView.swift`
- `Kessik/Features/Assistant/AssistantModels.swift`
- `KessikTests/SuggestionTests.swift`
- `project.yml`

`project.yml` is here only to put `SuggestionTests.swift` in the two test lists (and nothing else). It is also named by rows 22, 40, 46 and items 68, 69, 70, 72, 75 and 76, which never run at the same time.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5); Deep review of Start). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the files and close-outs above. Read the server verb of item 176 and list its record fields and the taint field.
3. Add the suggestion model and the calls (list, hide) in `AssistantModels.swift`. Treat a missing taint as tainted.
4. Build `SuggestionCard` with Hide and Start, the "Show fewer like this?" step after three hides of one kind, and the icon by source kind.
5. Write Start as one function with a switch on the source kind that has no default branch: board row to a reference card, job to the job card, mail or calendar to a new tainted topic, repo state to a recipe reference card. A kind the phone does not know does nothing.
6. Put up to three cards in the home screen slot that item 64 leaves in `ChatView.swift`.
7. Add `SuggestionTests` and add the file to the two lists in `project.yml`. The main test: for a mail suggestion and a calendar suggestion, Start calls no card verb and no reference verb and no `propose_handoff` path, and opens a topic marked tainted. Add: Hide records the source kind and never text; three hides raise the prompt; a missing taint is treated as tainted.
8. Ask for the independent Deep (Fable 5.2) review of the Start path, read only, in its own worktree. Fix its findings or record in the close-out why one stands.
9. Take screenshots of the cards and the prompt at the default size and AX5.

## Ask before building

Nothing. Answer 2 settled where suggestions show and when they refresh.

## Not in scope, whoever asks

- The task sheet and the Why hide this sheet (item 72), the Tasks tab (item 66), the suggestion verb (item 176).
- The trusted-sender job path (item 163, HELD).
- Any way for mail text, calendar text or a sender name to reach a job, a card, a reference or the clean-room writer.
- Honoring the proactive switches of the capabilities page (a follow-up once item 181 exists).

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; a test that a mail suggestion's Start never calls card or reference verbs. Add the Deep review's result to the close-out.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, section 5.

- Hide uses an inline Undo in place of an instant removal: the card dims to 0.4 in place with an outlined "Undo" capsule for 8 s, or until the next action, and only then records "hidden" and leaves with `Theme.Motion.standard`. Undo within that time records nothing.
- Quiet success on Start: the Start button turns into a check (`.symbolEffect(.bounce, value:)`, `.sensoryFeedback(.success, trigger:)`) before the card changes or leaves. No toast.
- A failed Start keeps the card, shows a line in `Theme.danger` and "Try again", and fires `.sensoryFeedback(.error, trigger:)`. Nothing fails silently.
- Kessik Home is chat-first (design section 1): a started suggestion shows the agent's activity (item 95's view) first; its terminal is only a quiet link in the job's detail.

## Added from item 98, 2026-12-10

Item 98 built the action machinery in `ChatCardView.swift` behind an optional `actions` parameter (passed state, in-progress spinner, success check, failure line with Try again, one send per tap). No card passes `actions` yet, and the four existing card kinds are read-only. This item adds the first actionable card (the suggestion card with Hide and Start), so it also does the wiring in `ChatView.swift`: set `newerMessageExists` with `ChatCardRules.newerMessageExists(...)`, set `waitsForOwner` from the job status, and pass `actions` for the suggestion card. Read the item 98 close-out first.

## Added from the item 56 Deep review, 2026-12-10

Item 56 makes every signature use the Face ID key, but no screen calls `BridgeLink.breakerOff` or any other signing path yet. When this item wires its first card that signs, prove it on the device: Face ID shows before the signature; a cancel sends nothing; the bridge log shows `use: biometric`. Record the result in the close-out.
