# 127. Make the Chat tab the one primary thread

*Opened 2026-12-10 from the item 125 scope (`docs/design/primary-thread-and-task-threads-2026-12-10.md`). The owner asked to start the new UI at once.*

**Model: Default (Opus 5.5). Lane BU. Waits on 126, home-server 218. Never runs with 124.**

Design input: `docs/design/primary-thread-and-task-threads-2026-12-10.md` sections 3, 6 and 10.2 (row 127). A full prompt is written before the build.

## Owner direction, 2026-12-10

The primary thread has no title, no three-dot menu, no way to delete it, and no write (new chat) button. There is no top menu and no New topic item (scope section 15). Earlier chats are reached from the drawer only, read only.

## Change, 2026-12-10

Item 130 now builds the drawer (Everything, projects in color, no Recents, no pen, Earlier chats under More). This item builds only the chat view side: paging, no title, no menu, sends to the primary thread. It waits on 130.

## Prompt, 2026-12-11

**Model: Default (Opus 5.5). Lane BU. Waits on 126, 130 (DONE) and home-server 218 (DONE). Never runs with 124. UI row: lands on its gates, no audit (owner direction); the owner reviews it on the phone.**

You build the chat view side of item 127. Read, in order: the owner direction and the change above (binding); the scope `docs/design/primary-thread-and-task-threads-2026-12-10.md` sections 3, 6, 10.2 and 15; the close-out of home-server item 218 at `/Users/zachshort/Developer/home-server/passoff/218-*.md` (read only), for the verb shapes; the close-outs of items 126 and 130 in `passoff/`; then `Kessik/Features/Assistant/AssistantView.swift`, `ChatView.swift`, `ChatOutbox.swift`, `AssistantModels.swift`, `ChatDrawer.swift` (`ChatTabState.openPrimary`, the stand-in rule item 130 added), `EarlierChatsView.swift` and `Kessik/App/Shell.swift`.

Session rules: files have no em dashes, no contractions, no emojis, straight quotes. The repo is public: no personal names, no private data, and never copy text from the reference app. Commit only your own files, by name. No Co-Authored-By trailer, no "Generated with". Do not push, do not merge into main. Do not edit PASSOFF.md or HANDOFF.md. Never retry a denied call. Xcode gates share one simulator through a wk queue; let a gate wait, and never wrap it.

Why: the owner talks to one agent in one chat that never ends. Tasks are their own threads in the Tasks tab (item 126). Old chats are history, reached only from the drawer.

What is fixed (do not reopen):
- The Chat tab always shows Everything, the primary thread (`convs` returns `primary`). It has no title, no three-dot menu, no delete, no write (new chat) button, no top menu and no New topic item.
- A send from the Chat tab sends `{"conv": null, "text"}` or the primary id; the mini routes it to Everything. Replace `openPrimary`'s stand-in rule (newest chat) with the `primary` id.
- The chat pages: it loads the newest 150 messages with `conv <id> 0 {"limit": 150}`, and loads older pages with `before` as the owner scrolls up, keeping the scroll position. Use `older` to know when to stop.
- An earlier chat opened from the drawer's Earlier chats is read only: no composer, a short line "This is an earlier chat. Send your message in Everything." and a button to go to Everything. A send there is never tried. `earlier-convs` feeds Earlier chats.
- A failed send that returns the fixed `EARLIER_READ_ONLY` or `CHANNEL_READ_ONLY` text shows that text and keeps the draft.
- Channel chats are never shown as chats (owner decision (c)); they are groups in Tasks.
- An old mini without `primary` in `convs`: keep item 130's stand-in rule as the fallback.
- Retire item 110 audit findings 2 and 5 (chat switching), as scope section 8 says.

Files it owns: Kessik/Features/Assistant/AssistantView.swift, ChatView.swift, ChatOutbox.swift, AssistantModels.swift, ChatDrawer.swift (only `openPrimary` and the Everything row), EarlierChatsView.swift, Kessik/App/Shell.swift (only if the Chat tab title or menu lives there), KessikTests/AssistantTests.swift, KessikTests/ChatTabTests.swift, KessikTests/EditionTests.swift.

Tests: Everything opens by the `primary` id; a send uses null or the primary id and never an earlier id; paging asks for `before` the oldest loaded id and stops at `older` false; an earlier chat has no composer; the fixed refusal texts keep the draft; the fallback for an old mini.

Gates: `xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); the same with `-scheme 'Kessik Home'` exits 0; `scripts/check-public.sh` clean. Append `## Close-out, <date>`: what changed, what the owner sees, and what is owed.

## Close-out, 2026-12-11

Builder Opus 5.5 (the item asks for Default; they match). Branch `row-127-build`, from main at 0b58c8a.

### What changed

- `ChatView.swift`: the root (Everything) has no header: no title, no three-dot menu, no delete, no pen. The shell's floating buttons are its only controls. The chat pages: the first load is `conv <id> 0 {"limit": 150}`; a progress row at the top loads `{"limit": 150, "before": <older>}` when the owner scrolls up, the message that was at the top keeps its place, and the row goes away when `older` is null. Only a new last message scrolls down. A refresh or a card change reads the newest page again and keeps the older pages above it. A mini that refuses the paged request (older than home-server 218) gets the old unpaged `conv <id>`. A send names Everything by its id, or null before the mini named it, never an earlier chat. A send refused with the fixed `EARLIER_READ_ONLY` or `CHANNEL_READ_ONLY` text shows that text and puts the draft back. An empty root takes Everything's id in place when the mini names it, so a send already aimed at it still lands. An earlier chat (`earlier: true`) keeps its back button, title and Delete menu, shows no starter, and in place of the chat box shows "This is an earlier chat. Send your message in Everything." with "Go to Everything". A send is never tried there.
- `ChatOutbox.swift`: the two fixed refusal texts, the earlier-chat line, `sendConv` and `sendPayload` (`{"conv": null | <primary>, "text"}`), `refusal` and `refused`.
- `AssistantModels.swift`: `earlier-convs` in the verb list; `Conversation.readOnly`; `AssistantReply.ConvList` (`convs`, `primary`) and `AssistantReply.ConvPage` (`messages`, `turn`, `readOnly`, `older`); `ChatPaging` (first page, older page, prepend, replace newest).
- `ChatDrawer.swift`: `openPrimary` opens by the `primary` id; with no id (an old mini) item 130's stand-in rule holds. The Everything row passes the id. Also, outside `openPrimary` and the Everything row, and needed for the rest: `ChatList.primaryIDs` and `primary(for:)` (per Mac, from `convs`), `refresh` decodes `ConvList` and passes the id to `openNewest`, `openNewest` puts Everything at the root when the id is known, the private `showPrimary`, and `openEarlier` (pushes the earlier chat over Everything); the Earlier chats sheet calls `openEarlier` in place of `open`.
- `EarlierChatsView.swift`: the list comes from `earlier-convs` (plain chats only, so no Everything and no channel). A mini that refuses the verb gets the drawer's chats, as item 130 built it. Delete takes the row out at once and puts it back on a failure; Undo reads the list again.
- `AssistantView.swift`: an earlier chat route (`.chat`) hides the shell's chat box; the pushed chat is built with `earlier: true`.
- Tests: `KessikTests/ChatTabTests.swift`, new class `PrimaryThreadTests` (9 tests): Everything opens by the primary id; the first load shows Everything and an empty root keeps its screen; a send uses null or the primary and never an earlier id; an earlier chat is pushed and a send goes to Everything; an earlier chat has no composer; the two fixed refusals keep the draft; paging asks for `before` the cursor (the oldest loaded id) and stops at `older` null; pages join in order; the old mini fallback.
- Item 110 audit findings 2 (Undo of the chat on screen) and 5 (refresh race across a Mac change) are retired: the Chat tab no longer switches chats (scope section 8).

### Files outside the owned list

- `KessikTests/ChatOutboxTests.swift`: one assertion flipped (a pushed `.chat` route now hides the shell's chat box), with a comment line.
- `ChatDrawer.swift` beyond `openPrimary` and the Everything row, as listed above. `Shell.swift` was not touched: the Chat tab's title and menu lived in `ChatView.swift`.

### Gates

- `xcodegen generate`: ok.
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, Executed 259 tests, with 1 test skipped and 0 failures, TEST SUCCEEDED.
- `xcodebuild test -scheme Kessik`: exit 65, Executed 519 tests, with 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`, the known one); its KessikHomeTests run Executed 259 tests, 1 skipped, 0 failures. This run built the final code.
- `scripts/check-public.sh`: exit 0, clean (generic half only; no personal word list in a worktree).

### What the owner sees

The Chat tab opens on Everything with nothing at the top but the shell's floating buttons. Scrolling up loads older messages 150 at a time. Earlier chats under More open over Everything with a back button, no chat box, the line and a "Go to Everything" button. A send from any tab lands in Everything.

### Owed

- Screenshots of the Chat tab, the drawer and an earlier chat were not taken (UI row, owner direction: the owner reviews it on the phone). A person check of paging on a long thread and of the scroll place after an older page loads.
- `AgentSurface.swift` still lists the agent place "chat.new" ("Menu > New chat") and `Shell.swift` routes it to `ChatTabState.newChat`. With this item that shows Everything (an empty root takes the primary id), but the place's name and path are stale. A later row retires or renames it.
- The Shell's "chat" place still says "on the chat on screen"; a wording change belongs with the agent surface row.

## Sign-off, 2026-12-11

Landed by fast-forward to f672e1d, no audit (UI row, owner direction). The Kessik gate built the final code: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, its Home tests 259 with 1 skipped and 0 failures; check-public clean. Files outside the list: `ChatOutboxTests.swift` (one assertion) and more of `ChatDrawer.swift` than named; accepted. Open: the agent place `chat.new` in `AgentSurface.swift` still says "Menu > New chat", and the Shell "chat" place text is out of date.
