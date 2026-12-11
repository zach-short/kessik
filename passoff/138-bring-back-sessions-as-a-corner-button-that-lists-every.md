# 138. Bring back Sessions as a corner button that lists every Claude session and opens it in the chat view

> **Claimed `IN FLIGHT` 2026-12-11.**

*Opened 2026-12-11, from the owner's message of that day: a Sessions button in the bottom corner that shows every Remote Control Claude session cleanly, and opens a session in the Claude chat view that Kessik has, not in the agent chat.*

**Model: Default (Opus 5.5). Lane CD. Waits on nothing. UI row: lands on its gates, no audit.**

## Who you are and what to read first

You pick up item 138 on the Kessik board. Read: this file; `Kessik/App/SystemTabShell.swift` (`bottomBars`, `minimizedTab`); `Kessik/App/Shell.swift` (`ShellSheet.sessions`, the routes that open it); `Kessik/Features/Sessions/SessionsView.swift` and its sheet; `Kessik/Features/Terminal/ReaderView.swift` (the chat view of a Claude session); `Kessik/SSH/Tmux.swift`.

Rules: own worktree; no em dashes, no contractions, no emojis, straight quotes; public repo, so do not copy text from other apps' screenshots; stage files by name; no Co-Authored-By trailer.

## Why this exists

The owner runs many Claude Code sessions on their Macs and wants one clean list of them on the phone, one tap from any tab.

## What is fixed

- A round button, the size of the minimized tab (58 pt), sits at the trailing end of the bottom bars, on the same line as the tab bar. The tab bar gets narrower to make room; the chat box keeps the full width. When the tab bar is minimized, the button stays at the trailing end of the box's line.
- The button opens the existing Sessions sheet (`ShellSheet.sessions`), at the large size.
- The list covers every Claude Code session on every saved Mac, grouped Working, Your turn, then Earlier, newest first in each group. Each row shows the session name, the Mac and the time.
- A tap opens the session in the reader (chat) view of the terminal screen, not the agent chat and not the raw terminal. The terminal stays one control away.
- Keep the Sessions actions that exist (start, archive, restore).

## Do these, in order

1. Add the corner button in `SystemTabShell` and the iOS 17 and 18 bottom layer.
2. Group the sessions list as above, with the state each session's hooks report.
3. Open a row in the reader view.
4. Tests for the grouping, and a simulator screenshot of each part.

## Ask before building

Nothing. If a session's state is not known, put it in Earlier and say so in the close-out.

## Not in scope, whoever asks

Sessions on other people's machines, the claude.ai session list, and starting a session from the agent.

## Hand back

The four Kessik gates as in item 135. Append a close-out section and commit your files by name.
