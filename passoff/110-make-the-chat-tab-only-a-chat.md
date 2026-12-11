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
