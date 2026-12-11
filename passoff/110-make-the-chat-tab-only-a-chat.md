# 110. Make the Chat tab only a chat

*Opened 2026-12-10, from an owner screenshot of the Chat tab on a device build (after items 95, 96 and 101).*

**Model: Default (Opus 5.5). Lane BD. Waits on 96 (done).**

## Who you are and what to read first

You are the builder of item 110 on the Kessik board. Read this file, then the close-outs of `passoff/95-*.md`, `passoff/96-*.md` and `passoff/101-*.md` (the chat-first Home, the system tab bar, the Chat tab top). Then `Kessik/Features/Assistant/AssistantView.swift`, `Kessik/App/Shell.swift` (the drawer: `ShellPlace`, `Drawer`), `Kessik/Features/Assistant/ChatView.swift`.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`. Do not push.

## Why this exists

The owner: "take all of the cards out of the assistant tab and put them into the three bar menu on the left so chat is truly just a chat window but you can ask things like jobs, shadow drafts etc and it displays in chat or takes you to that page". Today the Chat tab of Kessik Home is a page titled "Assistant" with a status line, a card of links (Jobs, Shadow drafts, About me, Server health, Send digest), the Recent chats list and Recently deleted. The owner wants the Chat tab to be one chat, as in the reference app the design follows, and everything else in the drawer.

## What is fixed

- The Chat tab opens straight into a chat: the most recent chat, or a new empty chat when there is none. The composer sends into it. The pen (new chat) stays reachable at the top of the chat, below the shell's floating buttons.
- The drawer (the three-bar menu) holds: the chats (newest first, with Select and delete as today), Recently deleted, and the places Shadow drafts, About me, Server health, Sessions, Remote, plus Send digest as an action. Jobs is the Work tab already; do not duplicate it in the drawer. Opening a chat from the drawer shows it in the Chat tab.
- The connection status line ("Mini online, local model ready") moves into the drawer header, or into Server health; it is not on the chat.
- Nothing the old page could reach becomes unreachable. Keep every existing route and its tests working.
- Asking in the chat ("show my jobs", "open shadow drafts") is item 105 (the agent surface and place cards); this item only moves the views. Do not build agent routing here.

## Do these, in order

1. Read how the Chat tab's `NavigationStack(path:)` and `ChatOutbox` decide where a send goes (`ChatOutbox.decide`), so the chat shown and the chat a send goes to are always the same one.
2. Move the links and the chat list into the drawer; make the Chat tab root a chat.
3. Keep the edge swipe rules of items 84 and 96: on the Chat tab root the left edge opens the drawer; on a pushed page it goes back.
4. Update tests: the drawer lists the places and the chats; the Chat tab root is a chat; a send from another tab lands in the shown chat.

## Ask before building

Nothing. If a choice is open, pick what makes the Chat tab most like a plain chat app and say so in the close-out.

## Not in scope

Agent routing from chat text (item 105). The public edition. New server calls.

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Screenshots of the Chat tab (empty and with a chat), the open drawer, and a drawer place opened, saved as `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-110-*.png`. Append `## Close-out, <date>`.

## Close-out, 2026-12-10

Built on Opus 5.5 (the board tier) on branch `row-110-build`. Simulator: iPhone 17, iOS 27.2, Kessik Home, dark, no Mac paired.

### What changed

- New `Kessik/Features/Assistant/ChatDrawer.swift` (Kessik Home only, so no `project.yml` change):
  - `ChatTabState`: the chat at the root of the Chat tab (`shown`) and the pages pushed over it (`path`). `aimSend` is the one place a send is aimed: it closes any pushed page and returns the instance of the chat on screen; a chat of another Mac gives way to a new chat on the active Mac (`ChatOutbox.decide`). `removed` puts a new empty chat on screen when the shown chat is deleted. `openNewest` opens the newest chat on the first load, unless the person already chose or sent. `adopt` keeps the screen when a new chat gets its id.
  - `ChatList` (`@Observable`, owned by the shell, in the environment): the chats, health, status line, repo sync, delete with Undo, restore, Send digest, and the drawer marks (spinner while a reply is written, dot for a chat changed since it was last on screen; the seen record is kept in `UserDefaults`, and a first install shows no dots).
  - `ChatDrawer`: the Kessik Home drawer, in the shape the owner asked for: the name as a large title with a round status button (tinted by the assistant state, opens Server health) and the status line under it; a short place group (Shadow drafts, About me, Sessions, then More with Server health, Remote and Send digest); Recents (newest first, one line, truncated, spinner or dot, the chat on screen highlighted, long press to delete, Select for several) with Recently deleted at the end; a fixed bottom bar with the account button, a Search field that filters the titles, and the pen. It moves as `Drawer` does and reads `Drawer`'s measures.
- `AssistantView.swift`: the Chat tab is a `NavigationStack` whose root is `ChatView(target: shown, root: true)`, with `.id(shown.instance)` and `.shellPagePushed(!path.isEmpty)` on the root. The old title row, status line, action card and chat list are gone. A send from any tab is handed off through `aimSend`, also when the page is first drawn after the send.
- `ChatView.swift`: `root` input. At the root: no Back button, the pen at the top right, the tab bar stays, and with no Mac a line "Add your Mac in Settings to chat with the assistant." with Open Settings. Deleting the chat on screen shows a new empty chat; a pushed chat still goes back. The chat reports its id and its reply state to `ChatList`.
- `Shell.swift`: `ShellPlace` gets `digest` and the old page's labels ("Shadow drafts", "Server health"); `folded` says what goes under More; `ShellDestination.confirmDigest` asks before the digest. Kessik Home draws `ChatDrawer`; the public edition keeps `Drawer`.
- `ChatOutbox.swift`: `decide` is `nonisolated` so the plain state can call it.
- Tests: `EditionTests.testTheDrawerHoldsTheOldAssistantPlaces` and the updated place lists; `ChatTabTests` (9 tests) in `AssistantTests.swift`: the root is a chat, the newest opens once, a send from another tab lands in the shown chat and closes a pushed page, a Mac change, deleting the shown chat, the id adoption, the Recents order and search, the marks.

### Choices

- `Kessik/Components/Drawer.swift` is not this row's file, and its panel cannot take a fixed bottom bar or a title button. So `ChatDrawer` repeats its backdrop and drag code (about 60 lines) and reuses its measures. A later row that owns `Drawer.swift` can give it a custom panel and remove the copy.
- The round button at the top of the drawer is the status mark (it carries the status line's color and opens Server health).
- A send while a page is pushed over the chat closes that page, so the person sees the chat that takes the message.
- Pinned is left out: the app has no pinning. Follow-up: pinning needs a server field and a row of its own.
- The unread dot is the phone's own record (`updatedAt` when last on screen), not a server field.
- Jobs is not in the drawer (the Work tab). A job card in a chat can still push Jobs over the chat.

### Gates

- `xcodegen generate`: ok.
- `xcodebuild test -scheme Kessik`: exit 65, Executed 484 tests, with 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`, the known one); KessikHomeTests Executed 180 tests, 1 skipped, 0 failures.
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, Executed 180 tests, with 1 test skipped and 0 failures.
- `scripts/check-public.sh`: clean (generic half only; no personal word list in a worktree).

### Screenshots

In `/private/tmp/claude-503/s/573776725330/scratchpad/shots/`: `row-110-chat-empty-nomac.png` (the Chat tab root: an empty chat, the no-Mac line, the pen, nothing under the floating buttons, the tab bar), `row-110-drawer-nomac.png` (the open drawer), `row-110-drawer-more.png` (More open), `row-110-recently-deleted-pushed.png` (a pushed page from the drawer), `row-110-drawer-place-drafts.png` (the Shadow drafts sheet from the drawer, empty with no Mac), `row-110-chat-with-messages-fixture.png` and `row-110-drawer-several-chats-fixture.png` (the newest chat on screen and the drawer with five chats, a spinner and two dots). The last two used a temporary launch-environment fixture that is not in the commit.

Seen in the simulator: the edge swipe on the pushed Recently deleted page went back; the same swipe on the root opened the drawer.

### Not seen

A real Mac (sends, replies, the spinner from a live reply, delete with Undo, Send digest), the Search filter on screen (another session took the shared simulator while it was being checked; the filter is covered by a test), Select mode, AX5, light mode, VoiceOver, iOS 17 and 18, the public edition at run time.

Owed: the spinner is known only for a chat whose screen is open. When another chat replaces it on screen, its spinner stops, although the Mac may still write the reply; the dot then shows on the next drawer load.

## Fix round, 2026-12-10

From the board session's read of the screenshots.

1. The empty chat no longer shows the four place tiles (`ChatStarterChips`: Active jobs, Drafts, About me, Health digest). Those places are in the drawer. The "Try asking" prompts and the no-Mac line with Open Settings stay. `ChatView.swift` was the only caller; the struct stays in `ChatCardView.swift` (not this row's file) with its picture test in `ChatCardTests`. No test checked the tiles in the chat.
2. The first `row-110-drawer-several-chats-fixture.png` was taken after another session's app took the shared simulator. It was taken again with the same temporary fixture, which is again not in the commit.

Gates after the change: `xcodegen generate` ok. `xcodebuild test -scheme Kessik`: exit 65, Executed 484 tests, with 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`); KessikHomeTests Executed 180 tests, 1 skipped, 0 failures. `xcodebuild test -scheme 'Kessik Home'`: exit 0, Executed 180 tests, with 1 test skipped and 0 failures. `scripts/check-public.sh`: exit 0, clean.

New screenshots in `/private/tmp/claude-503/s/573776725330/scratchpad/shots/`: `row-110-fix-chat-empty.png` (a new empty chat from the drawer pen: no tiles, the no-Mac line, Try asking), `row-110-fix-drawer-several-chats.png` (the drawer with five chats, the chat on screen highlighted, a spinner and two dots), `row-110-fix-chat-fixture.png` (the newest chat on screen).

`ChatStarterChips` now has no caller in the app. A row that owns `ChatCardView.swift` can remove it with its test.

## Audit fixes, 2026-12-10

The audit was non-blocking. Three findings fixed on this branch:

1. A drawer delete of the chat on screen now moves the screen to a new empty chat before the Mac answers (`ChatTabState.beginDelete`). Until the answer, a chat being deleted cannot be opened, opened as the newest, or take a send (`aimSend` gives a new chat). Test: `testNoSendCanAimAtAChatBeingDeleted`.
2. Select all, Select none and Delete in the drawer act only on the rows the search shows (`ChatList.toggleAll`, `allSelected`, and the intersection in Delete). Test: `testSelectAllActsOnTheVisibleRowsOnly`.
3. Seen is now the time a chat was on screen, kept per Mac and chat id. It is noted when a chat loads, after a send, when a reply ends on screen, when the chat leaves the screen, and on each load for the chat on screen. A chat the person wrote in, or a new chat from the pen, shows no dot for its own change. Tests: `testSeenIsKeptPerMac` and the updated marks test. The old store key `chatSeen` is no longer read; the first load per Mac seeds the new record, so no dots show after the update.

Owed: Undo after deleting the chat on screen restores the row in Recents, but the screen stays on the new empty chat (audit finding 2). The known refresh race across a Mac change is owed (audit finding 5).

Gates after merging main (main brought code): `xcodegen generate` ok. `xcodebuild test -scheme Kessik`: exit 65, Executed 484 tests, with 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`); KessikHomeTests Executed 185 tests, 1 skipped, 0 failures. `xcodebuild test -scheme 'Kessik Home'`: exit 0, Executed 185 tests, with 1 test skipped and 0 failures. `scripts/check-public.sh`: exit 0, clean.

## Sign-off, 2026-12-10

Builder Opus 5.5, branch `row-110-build` (6168a51), with two fix rounds: the board session's screenshot review (the four tiles out of the empty chat; the drawer shot taken again) and audit findings 1, 3 and 4. Audit by Opus 5.5 on `row-110-audit`: non-blocking, gates reproduced, mutation checks on `aimSend` red. The audit fixes landed on the builder's gates (Kessik exit 65 with only the known image test; Kessik Home exit 0, 185 tests; check-public clean), run on the tree merged with main, without a second audit: the three fixes are small and each has a new test. Landed on main by merge.

Findings, open:
- 2: Undo after deleting the chat on screen restores the row but keeps the new empty chat on screen.
- 5: a refresh in flight across a Mac change can write the old Mac's chats into the list (older race, now run more often).
- 6: the Jobs count, the Server health subtitle and the failure Notice of the old page are gone or smaller. Jobs is the Work tab by design.
- The drawer copies about 60 lines of `Kessik/Components/Drawer.swift`; a row that owns that file can add a custom panel and remove the copy. `ChatStarterChips` in `ChatCardView.swift` has no app caller now.
- Not seen: Search on screen, Select mode, anything with a real Mac.
