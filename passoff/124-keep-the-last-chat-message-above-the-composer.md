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

## Close-out, 2026-12-11

Builder Sonnet 5.5 (matches the Mechanical row). Branch `row-124-build`, from main at f5a6f66.

### What changed

- Cause: the chat page sits in a NavigationStack inside the tab, and a stack does not take the safe area bar of the chat box (the same effect item 96 found at the top). So the list could end under the box.
- `Shell.swift`: `tabComposer` reports its top edge in screen coordinates (`composerTop`, nil when no box shows). `scrollingPage` passes it down as the environment value `shellComposerTop`.
- `ChatView.swift`: the list measures its own bottom edge, and when the box reaches into it adds the overlap as a bottom content margin (zero when the list already ends above the box). It follows the box height, the keyboard and the tab bar, because it compares screen positions. A change of the overlap scrolls the newest message into view. A read only chat (no box) adds nothing.
- No change to a send, the drawer, the composer design or the tab bar.

### Gates

- `xcodegen generate`: ok.
- Kessik: exit 65, Executed 519 tests, 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`, the known one).
- Kessik Home: exit 0, Executed 259 tests, 1 skipped, 0 failures, TEST SUCCEEDED.
- `scripts/check-public.sh`: exit 0, clean.

### Owed

- No screenshots: the Home app in the simulator stops at the device passcode lock screen, and entering a passcode is not allowed. A person check on the phone: a long chat at the bottom with one line, three lines and the keyboard up, with the tab bar shown and minimized. The fix is built from the cause above, not seen running.

## Sign-off, 2026-12-11

Landed by fast-forward, no audit (UI row, owner direction). Gates on the final code: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, Kessik Home exit 0 (259 tests, 1 skipped), check-public clean. Not seen on screen: the owner checks a long chat with a one-line and a three-line composer and the keyboard up. Open: the iOS 17 and 18 shell path does not report its composer top.
