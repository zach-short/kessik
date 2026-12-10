# 78. Answer in the chat with clean cards for jobs, drafts, facts and health

*Opened 2026-12-10, from the owner's review of the build on the phone.*

**Model: Default (Opus 5.5). Lane AA. Waits on 77, /Users/zachshort/Developer/home-server/passoff/README.md item 187.**

## Who you are and what to read first

You are the builder of item 78 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item.

Read these first, in this order:

1. This file, all of it.
2. The close-out of home-server item 187 (`/Users/zachshort/Developer/home-server/passoff/187-*.md`, read only): the `view` field on assistant messages and its fixed values.
3. `Kessik/Features/Assistant/ChatView.swift`, `AssistantModels.swift` (the verb allowlist and replies), `JobsView.swift`, `DraftsView.swift`, `FactsView.swift`, `HealthSheet.swift`, `AssistantStyle.swift` (status chips).
4. The prototype board "Kessik Home, v2": the Active jobs, Drafts, About me and Health digest cards.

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

The owner wants the Chat tab to be the one place they ask things: "what jobs are running", "any drafts", "what do you know about me", "health digest". Today the answer is plain text, or they must open another tab. The answer should come back as a clean card inside the chat, like a calm assistant app does it.

## What is fixed

- The card data never passes through the model. The assistant message carries only a `view` name from a fixed set (`jobs`, `drafts`, `facts`, `health`; see item 187). The phone fetches the card's data with the existing verb (`jobs`, `drafts`, `facts`, `health`) and draws it natively. An unknown `view` draws nothing.
- A card shows a title, a short muted note (for example the count or "checked just now"), and up to five rows, each with a status dot, a title, one muted line and a status chip from `AssistantStyle`. A "See all" row opens the existing full page (Jobs, Drafts, Facts or the health sheet).
- A card never has an approve, send or delete button. Approvals stay on the existing signed card flow.
- An empty chat shows four starter chips: Active jobs, Drafts, About me, Health digest. A tap sends that text as a normal message.
- A card refreshes when it appears and on pull to refresh of the chat; it does not poll.
- Use `Theme` tokens. The assistant's text sits in a soft bubble; the user's text in the accent bubble the build already has.

## Do these, in order

1. Decode `view` on conv messages (optional field, unknown values ignored).
2. Build `ChatCardView` with the four kinds, each fed by its verb, with loading, empty and error states from `PageState`.
3. Render it under the assistant message that names it. Add the starter chips to the empty chat.
4. Tests: decode with and without `view`, an unknown `view` draws nothing, each kind maps to the right verb, no card kind exposes an action that changes data.
5. Gate, then the close-out.

## Ask before building

Nothing.

## Not in scope, whoever asks

- Any data inside the model's text or inside `view`.
- New verbs on the mini (item 187 owns the server side).
- The task sheet (item 72) and choices chips (item 73).

## Hand back

Same gate as item 77. Append a `## Close-out, <date>` section to this file. Commit by name.

## Close-out, 2026-12-10

Built on 2026-12-10 by Opus 5.5 (the assigned Default tier), on branch `row-78-build`, from main at c25c562. Not merged, not pushed (the coordinator holds the merge).

### What changed and why

- `AssistantModels.swift`: `Assistant.Message` decodes `view` as `ViewName`, which never fails a decode. A value outside `jobs`, `drafts`, `facts`, `health` (another word, other case, another type, null, absent) is no card. `cardKind` is nil for a user message.
- `ChatCardView.swift` (new): `ChatCardKind` (verb, numbers, title, starter text, See all destination, empty and error sentences); `ChatCardContent.make`, plain values that turn verb data into a short note and at most five rows; `ChatCardFeed`, one entry for each kind per chat screen, loaded when a card appears and on pull to refresh, with no poll, old data kept while a refresh runs; `ChatCardView` (a `CalmCard` with a `CardHeaderRow`, rows with a status dot, title, one muted line and a chip, and a See all row); `ChatCardSkeletonRow` for loading (no spinner); `ChatStarterChips`.
- `ChatView.swift`: a card under the assistant message that names it; the four starter chips (Active jobs, Drafts, About me, Health digest) above "Try asking" in an empty chat. A chip tap calls `outbox.submit`, so the text goes the item 77 way as a normal message, and item 187 answers it with a fixed reply and its view. Pull to refresh on the chat reloads messages (not while a reply runs) and every card on screen. See all pushes `AssistantRoute.jobs`, `.drafts` or `.facts`; health opens `HealthSheet`.
- Card data comes only from the read verbs `jobs`, `drafts 50`, `facts`, `health`. Rows are not buttons. No card has an approve, send or delete control.
- Tokens: `Theme.Radius`/`card()`, `Theme.Space`, `Theme.Motion.fade` for the data change, `PressStyle` on the chips, `RowPressStyle` on See all. Status chips are `JobStatus` and `Chip` from `AssistantStyle.swift`.
- Coordinator request (from item 83): `ChatOutbox.wantsFocus` added next to `draft`; the starter sample tap in `ChatView` sets it. Item 82 wires the Shell side.
- `KessikTests/ChatCardTests.swift` (new, 10 tests) and `project.yml` (the file in the Home-only excludes and includes): decode with and without `view`, unknown and wrong-type `view` draw nothing and do not fail a conv, user message has no card, each kind maps to its verb and builds a valid request line, no kind feeds from a verb that changes data and See all only opens a page or the health sheet, the four starter texts, five-row cap and notes, card state from loading to empty, error, offline and ready (old data kept on a failed refresh), and a render of each kind.

### Gates

- `xcodebuild test -scheme Kessik ...`: exit 65. Executed 403 tests, with 1 failure (ImageUploadTests.testOtherImagesBecomeJPEG, the known one); Executed 139 tests, with 1 test skipped and 0 failures (KessikHomeTests).
- `xcodebuild test -scheme 'Kessik Home' ...`: exit 0. Executed 139 tests, with 1 test skipped and 0 failures. This run came before two small edits (the "1 job running" plural and the test window height); the Kessik scheme run above holds the same bundle after them.
- `scripts/check-public.sh`: exit 0, clean (the personal word list is not in a worktree, so only the generic half ran).

### Still open

- The brief says the user's text sits in "the accent bubble the build already has" and the assistant's text in a soft bubble. The build has chat layout 3: the user's text in a grey bubble, the assistant's text plain with no bubble. The premise is false, so `Bubble` was not changed. The owner chooses.
- The health row words ("Answers your chats", "Sorts mail and messages") and the card notes are the builder's words; the owner may want others.
- `turn_view` is not read: the chat polls `conv`, which already carries `view` on each message.
- `docs/agent-protocol.md` does not yet list `view` (open from item 187).
- No run on a phone against a live Mac.

### Audit fixes (commit 28b75b0)

1. A card that appears again within 45 seconds of its last check does not fetch; pull to refresh and Try again always fetch (`ChatCardFeed.freshFor`, `load(force:)`).
2. Pull to refresh reloads the cards first, then the messages; a running reply is polled in its own task, so the refresh ends at once. The task is cancelled when the chat closes.
3. An old chat shows no starter chips until its messages came back (`ChatView.showsStarter`), so a chip never sends into it by mistake.
4. The card note is drawn in a one-minute `TimelineView`, so "Checked just now" turns into "Checked at <time>".
5. At accessibility text sizes the status chip goes under the row text, and the starter chips take one column and may wrap to two lines.

Tests added for 1 and 3 (`ChatCardTests`, now 12 tests).

For item 84: `ChatOutbox.wantsFocus` is set by the starter sample tap but nothing clears it yet. The side that reads it (the composer of items 82 and 83) should set it back to false once it has focused the box.

Audited by Opus 5.5 (non-blocking only), fixes 1 to 5 applied, signed off 2026-12-10.
