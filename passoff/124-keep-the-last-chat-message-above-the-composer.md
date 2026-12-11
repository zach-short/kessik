# 124. Keep the last chat message above the composer

*Opened 2026-12-10, from the owner's screenshot at 22:24: the last assistant line ("A card is ready for you to approve.") showed behind the Message field, readable through it, at the bottom of a long chat.*

**Model: Mechanical (Sonnet 5.5). Lane BR. Waits on 105.**

## Who you are and what to read first

You are the builder of item 124 on the Kessik board (`PASSOFF.md`). Read `passoff/96-*.md` (the system tab bar and the composer in a bottom safe-area bar) and `passoff/110-make-the-chat-tab-only-a-chat.md`, then `Kessik/App/Shell.swift` (`scrollingPage`, `tabComposer`) and `Kessik/Features/Assistant/ChatView.swift` (the message list, its bottom margin and its scroll to the newest message).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.

## Why this exists

The newest message is the one the owner reads. When it sits under the composer, the chat looks broken and the owner misses what the agent said.

## What is fixed

- At the bottom of the chat, the newest message ends above the composer with the normal gap, at every height of the composer (one line and several lines), with the keyboard up and down, and with the tab bar shown and minimized.
- Scroll to the newest message lands it fully above the composer.
- No change to where a send goes or to the drawer.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Find why the bottom inset of the chat list does not cover the composer bar (for example the chat is not a `scrollingPage`, or the safe-area bar height is not applied to its scroll content).
3. Fix it, and take simulator screenshots of a long chat at the bottom: one-line composer, three-line composer, keyboard up. Save them under the session scratchpad and look at each.

## Not in scope

- The composer design, the tab bar, the drawer.

## Files it owns

Kessik/App/Shell.swift, Kessik/Features/Assistant/ChatView.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Append a `## Close-out, <date>` section to this file.
