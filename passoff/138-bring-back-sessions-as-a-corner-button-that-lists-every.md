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

## Close-out, 2026-12-11

**What changed and why.**
- `SystemTabShell` draws a round Sessions button (`SessionsCornerButton`, 58 pt, the size of the minimized tab) at the trailing end of the tab bar's line. The tab bar is narrower by the button and a gap; the chat box keeps the full width. When the tab bar minimizes, the button stays where it is and the box narrows on both sides, so the minimized tab, the box and the button share one line. The keyboard hides the button with the tab bar. Pushed pages still show only Back (ca7d1ef kept).
- iOS 17 and 18: `Shell.bottomBar` puts the same button in `PillTabBar`'s trailing slot. `Shell` passes the button's action (`ShellRoute.sessionsButton`) to both shells, in Kessik Home only; the public edition keeps its Sessions tab and no button.
- The Sessions sheet opens at the large size (`ShellSheetPresentation` selects `.large` for `.sessions`; the detents stay medium and large).
- `SessionSections` (in `SessionsView.swift`) turns the sheet's groups into Working, Your turn, then Earlier, newest first in each by the hook's last state change, else the session's start. Needs input joins Your turn. A starting row stays at the top of Working. `SessionsSheet` draws the three groups; the archived and unreachable rows stay in Earlier after the live ones.
- A tap on a row opens the terminal screen in the reader view: `SessionsView.attach` sets the reader setting on before it opens the terminal. The Reader and Terminal picker in the status line stays one tap away.
- Start, archive (swipe and menu), restore and Archived sessions are unchanged.
- Screenshot-only launch arguments: `-KessikSampleSessions` (made-up sessions, opens the sheet) and `-KessikSampleMinimized` (starts minimized).

**Fixed.** Tests in `KessikTests/SessionSectionsTests.swift`. Kessik: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing. Kessik Home: exit 0. `scripts/check-public.sh`: clean.

**Questions answered.** Nothing was asked.

**Left owed.**
- In Earlier, by unknown state: a session whose state is `unknown` (no agent-status file and nothing the pane fallback could read), and every plain shell (a tmux session that is not Claude, so it has no Claude state). Rows from the stored summary keep their last known group but carry no time, so they sort in Mac order.
- The tap sets the saved reader choice on, so a person who chose Terminal gets Reader again on the next tap from Sessions. A per-launch reader flag on `TerminalScreen` would avoid that; that file was not this row's.
- `ShellChrome.sessionsButton` is now unused (still false, still tested in `EditionTests`); a later row can remove it.

## Sign-off, 2026-12-11

Builder: Opus 5.5, worktree agent-a4628ac0ebf9e6aee, branch row-138-build. No relay passes. Not audited: UI row, lands on its gates (the owner reviews UI rows on the phone); the change to Shell.swift and SessionsSheet.swift outside the listed files was read by the coordinator and judged necessary (the list is drawn in SessionsSheet.swift, and Shell.swift wires the button on iOS 17 and 18). Landed on main at 3d85db7 by fast-forward, base unmoved, gates as the builder ran them. Open: the five questions in the close-out (the Reader setting is turned on by a tap from Sessions; plain shells sit in Earlier; summary rows have no time; ShellChrome.sessionsButton is unused).
