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
