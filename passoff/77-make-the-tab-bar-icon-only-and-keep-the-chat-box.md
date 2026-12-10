# 77. Make the tab bar icon only and keep the chat box above it on every tab

*Opened 2026-12-10, from the owner's review of the build on the phone (screenshot of the Chat tab).*

**Model: Mechanical (Sonnet 5.5). Lane AA. Waits on 60, 62.**

## Who you are and what to read first

You are the builder of item 77 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need.

Read these first, in this order:

1. This file, all of it.
2. `Kessik/Components/PillTabBar.swift`, `Kessik/Components/PillComposer.swift`, `Kessik/App/Shell.swift` (the bottom bar and the composer), `Kessik/Features/Assistant/ChatView.swift` (where the chat sends).
3. The close-outs of items 59 and 60 (floating chrome and the shell).
4. The prototype board "Kessik Home, v2" describes the target: an icon only bar with the icons spread across it, and the chat box above the bar on every tab.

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

The owner wants the bottom of the app to feel like a calm assistant app: a chat box that is always there, so the owner can start talking from any tab, and a quiet tab bar of icons with no words under them. Today the bar shows a word under each icon and the icons sit close together, and the chat box shows only on the Chat tab.

## What is fixed

- The tab bar shows icons only. No visible label under or beside an icon, at any text size. Each tab keeps its accessibility label, and a long press still shows the name large (the existing accessibility size behavior), so VoiceOver and large text users lose nothing.
- The icons spread evenly across the bar's full width, each with a touch target of at least 44 by 44 points. The selected tab shows with the existing selected pill, not with a word.
- In Kessik Home, the chat box (`PillComposer`) sits above the tab bar on every tab (Chat, Tasks, Work). Sending from any tab switches to the Chat tab and sends the text into the open chat, the same path as typing there. The + and microphone buttons behave as they do on the Chat tab.
- In the public edition nothing changes about where the composer shows, except the icon only bar.
- Use `Theme` tokens only. Keep the existing glass and the floating layout of item 59.
- When the keyboard is up, the bar hides and the composer rides the keyboard, as on the Chat tab today.

## Do these, in order

1. Change `PillTabBar` to icon only, evenly spaced, 44 point targets, labels kept for accessibility. Update its preview.
2. Move the composer out of the Chat page into the shell for Kessik Home, so it shows above the bar on every tab. Sending from another tab selects Chat first, then sends. Keep one composer instance, so typed text is not lost when the tab changes.
3. Make sure the content of every tab has bottom padding for the composer plus the bar, so the last row of a list is never hidden.
4. Tests: an `EditionTests` or new test that the Home edition shows the composer on every tab and the public edition only on Chat; a test that sending from Tasks selects Chat.
5. Gate, then the close-out.

## Ask before building

Nothing. The owner asked for this in words.

## Not in scope, whoever asks

- Chat answers as cards (item 78).
- Any change to what the tabs hold, their order or their icons' meaning.
- Animations and gesture polish beyond what the move needs (the polish audit will write its own rows).

## Hand back

Gate: `xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); `xcodebuild build -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` exits 0; `scripts/check-public.sh` clean. One xcodebuild at a time on this Mac: wait with `until ! pgrep -x xcodebuild >/dev/null; do sleep 20; done`. Append a `## Close-out, <date>` section to this file. Commit by name.

## Close-out, 2026-12-10

Built on branch `row-77-build`.

- `PillTabBar`: icon only. Each tab fills an equal share of the bar, with a target of at least 44 by 44 points (`PillTabBar.minTarget`). The selected pill stays. The accessibility label and the long press large view stay. `showsLabels(at:)` is gone, since no size shows a word.
- Kessik Home: the shell draws one `PillComposer` above the bar on every tab (only while the assistant switch is on). Its draft lives in the new `ChatOutbox` (Kessik/Features/Assistant/ChatOutbox.swift, Home only), so text survives a tab change. Sending selects Chat (`ShellTab.tabAfterSend`), then sets `ChatOutbox.pending`. An open `ChatView` takes it and sends. With no chat open, `AssistantView` pushes a new chat, which takes it. While a reply is running the text goes back into the box.
- `ChatView` lost its own composer. The starter samples now fill the shared box. No auto focus on the box after a sample (the box has no focus hook).
- The shell bottom inset holds the box and the bar, so every page keeps its last row clear of both. With the keyboard up the bar hides and the box rides the keyboard.
- Public edition: composer unchanged (inside `AgentChatView`, Chat only).
- The Chat tab of Kessik Home had no + or mic before (`ChatView` had a plain box), so the shared box shows none either. Nothing to wire.
- Tests: `EditionTests` (box on every tab in Home, Chat only in public; send from any tab selects Chat), `FloatingChromeTests` (icon only bar, 44 point target, labels kept).
- Not run: Home test bundle (only the Home build was in the gate). Not seen on a device.

Sign-off, 2026-12-10: builder Sonnet 5.5, auditor Opus 5.5 (separate worktree), branch row-77-build, relay passes 0, fix rounds 1 (a counter could send a stale message into an old chat, blocking, fixed: hand-off follows the navigation path and a send id). Also fixed: N1 bounce notice, N2 failed text kept, N3 shared box hidden on pages with their own field, N4 tests on the real hand-off, N5 Mac change starts a new chat. Files outside the owned list (AssistantView.swift, ChatOutbox.swift, FloatingChromeTests.swift) allowed by the board runner. Not re-audited after fix round 1 (open). Open: N6 the selected pill width; N7 a sample tap does not focus the box (all open).

Audit 2 (Opus 5.5, fresh worktree): B1 closed, non-blocking only. Fixed after audit 2: a second send no longer replaces a waiting one (N8), no send into a chat being deleted (N9), a notice when no Mac is active (N10), ChatOutbox on the main actor (N11), a repeated notice restarts its timer (N12). Open: N6, N7, and the view-level path push and 1 second expiry are tested only through ChatOutbox (all open).
