# 81. Record the owner's calls on the tab bar, the drawer and the red accent

*Opened 2026-12-10, from proposed row P2 of `docs/design/polish-audit-2026-12-10.md` (findings N1, N2, F8, L10 (the user bubble color)).*

**Model: Default (Opus 5.5); scope only, no code. Lane AD. Waits on -.**

## Who you are and what to read first

You are the builder of item 81 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/polish-audit-2026-12-10.md`: the section "How this was checked" and the findings named above.
3. The files in "Files it owns" below, and the close-outs of the items in "Waits on".
4. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask the owner first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command the owner runs; print it.
- The `agent` user never gets access to the owner's home folder or the owner's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

Three design questions in the audit change what later rows build, and only the owner can answer them. This row asks them, with the audit's recommendation for each, and records the answers in one short note so the build rows can read them. It writes no code.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

The owner answers four questions. Each has the audit's recommendation. Ask them in this order, one at a time, with the options and the recommendation in plain words.

1. **Tab bar on iOS 26 (finding N1, `Components/PillTabBar.swift`, `App/Shell.swift:454-466`).** **Owner's call.** The custom floating pill has no selection slide, no minimize on scroll and no iPad behavior, and it will age with each iOS release. The file comment says the system bar could not hold a separate round button on iOS 17; on iOS 26 it can. Option (a): on iOS 26 use the system `TabView(selection:)` with `Tab(...)` values for the tabs plus one `Tab(role: .search)`-style trailing tab for Sessions, `.tabBarMinimizeBehavior(.onScrollDown)`, and `.tabViewBottomAccessory { PillComposer(...) }` (all iOS 26); keep the custom pill only as the iOS 17 to 18 path. A trailing tab that opens a sheet is done by intercepting the selection in the binding and presenting the sheet without changing the tab. Option (b): keep the custom bar on every version and apply M2, M3, T2 and L3. **Audit recommendation: (a)**, because the system bar brings the glass morph, the minimize on scroll and the correct hit behavior at no cost.
2. **Drawer or sheet (finding N2, `Components/Drawer.swift`, `App/Shell.swift:426-428`).** **Owner's call**, per edition. A left drawer under a menu button is the Android navigation pattern. Option (a): keep the drawer, because channels need a persistent list, and make it interactive (M7) and raised (L11). Option (b): open channels as a `.sheet` with `.presentationDetents([.medium, .large])` from the middle pill, and move Drafts, About me, Health and Archived into the avatar sheet. **Audit recommendation: (a) for Kessik Home** once channels land, because a channel switch is frequent and a sheet costs a second gesture; **(b) for the public edition**, which has three places and no channels.
3. **Which uses of the red accent move (finding F8, `Components/Notice.swift:23-29`).** **Owner's call.** The accent red means the brand, the selected tab, the send button and an error. The error red is too close to the accent. Either keep the accent and give errors a separate `Theme.danger` (the audit proposes dark `rgb(1.0, 0.55, 0.30)`, an orange-red, because `rgb(1.0, 0.45, 0.42)` is too close), or move the accent. The question for the owner: which of these keep the red (brand, selected tab, send button, error)? The audit's lean: the red stays on the brand, the selected tab and the send button, and the error moves to the orange-red `Theme.danger`.
4. **The user bubble color (finding L10, `Features/Assistant/ChatView.swift:296-311`, `Features/Agent/AgentChatView.swift:429-446`).** Not on the audit's owner's call list, but the owner's capture shows a red user bubble. The audit recommends a neutral bubble (`Theme.surfaceRaised`), because a red bubble makes the person's own words look like an error. Ask it with question 3, since it is one more use of the red.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `docs/design/polish-decisions-2026-12-10.md` (new, one short decision note)

No other row names a file under `docs/design/` with this name.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so.
2. Read the audit findings N1, N2, F8 and L10 and the sections that cite them. Read the owner's current board rows 77 and 63 for the state of the bar and the drawer.
3. Ask the owner the four questions above, one at a time. Do not guess an answer. The owner may answer "as recommended" for each.
4. Write `docs/design/polish-decisions-2026-12-10.md`: for each question, the decision, the one-line reason, and the rows that read it (82, 84, 85, 80's F8 step, 86 and 87's bubble step). Under 60 lines, in the document style of the repository.
5. Hand back with the four answers listed, so the board runner can release rows 80 (F8 step), 84, 85, 86 and 87.

## Ask before building

All four questions above are asked here. Questions 1 to 3 are the owner's calls named by the audit; each is marked **owner's call**. Do not build or open any other row's file.

## Not in scope, whoever asks

- Any Swift change, any screenshot, and any build of the options.
- Choosing for the owner.

## Hand back

Gate: `scripts/check-public.sh` is clean, and the file contains no em dash, no contraction, no emoji and no personal name. There is no Swift change, so there is no xcodebuild run.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Answers, 2026-12-10

The owner answered the four calls in chat on 2026-12-10:

1. Tab bar: the system iOS 26 tab bar, icons only, with the chat box above it.
2. Channels: keep the drawer, and make it interactive (follows the finger, depth, a spring, an edge swipe).
3. The red accent: the accent color is set per channel, in the channel settings. The default palette and the rules come from the owner's observation notes of a reference assistant app (pending); until then, keep red for the brand and the send button, and move errors to their own `danger` color.
4. The user's bubble color: set per channel, the same as item 3.

Item 3 and 4 need a per channel color setting. Item 91 (the agent marks and the picker) stores the channel's mark on the phone per channel id; the channel color is stored the same way, beside it.
