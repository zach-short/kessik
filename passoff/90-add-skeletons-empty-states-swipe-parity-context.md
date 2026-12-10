# 90. Add skeletons, empty states, swipe parity, context menus and haptics to the Assistant lists

*Opened 2026-12-10, from proposed row P11 of `docs/design/polish-audit-2026-12-10.md` (findings F3, F5, F9, M10, M12, T1, T5, T10, N6, N7, N11, L8, C4, C6, C7, C8).*

**Model: Mechanical (Sonnet 5.5). Lane AL. Waits on 80, 67 (JobsView.swift part).**

## Who you are and what to read first

You are the builder of item 90 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

The Assistant lists show nothing and then everything, empty lists are a gray sentence in an outlined box, lists differ in swipe and row style, and switches and buttons come in two looks. This row gives the lists skeletons, real empty states, matching swipes, context menus, haptics and one switch tint.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`. The `JobsView.swift` part waits for item 67 (the Work tab), which names that file.

**F3, skeletons (`Components/SkeletonRows.swift`, used nowhere today; spinners at `CalmState.swift:14-18`, `CapabilitiesView.swift:44`, `HealthSheet.swift:44`; text at `AssistantView.swift:208`).** Loading is a spinner or the word "Loading". Use `SkeletonRows(count: 3)` in Jobs, Drafts, Facts, Capabilities and Health until `loaded`, or `.redacted(reason: .placeholder)` on a sample row. Cache the last list in memory per page so a return visit shows it at once.

**M10, state change (`CalmState.swift:12-18`, `CapabilitiesView.swift:43-46`, `HealthSheet.swift:44`, `JobsView.swift:28`, `DraftsView.swift:37`).** Content replaces the spinner in one frame. Wrap the state switch in `.animation(Theme.Motion.fade, value: state.kind)` and give the content `.transition(.opacity)`.

**M12, shimmer (`SkeletonRows.swift:21-25`).** The skeleton pulses the whole card with `easeInOut(1)`. Mask a `LinearGradient` whose start point animates from -1 to 2 over 1.4 s with `.linear(duration: 1.4).repeatForever(autoreverses: false)`. Keep the Reduce Motion guard (a still skeleton).

**F5, empty states (`AssistantView.swift:208-214`, `JobsView.swift:29-36`, `DraftsView.swift:38-44`).** An empty list is a gray sentence in an outlined box. `Components/EmptyState.swift` exists and is not used on these pages. Use a symbol, a title, one sentence and one action, centered: `ContentUnavailableView { Label("No jobs yet", systemImage: "hammer") } description: { Text(...) } actions: { Button("Ask the assistant") { ... } }` (iOS 17).

**F9, disabled job rows (`JobsView.swift:176`).** A failed or starting job row is disabled, so a tap does nothing. Let the tap open a short `.sheet` with `SheetScaffold` that says why and what to do.

**T1, haptics.** Map: approve, save, restore `.success`; failed request `.error`; archive and delete `.impact(weight: .medium)`; toggle `.selection`; pull to refresh finished `.impact(weight: .light)`. Use `.sensoryFeedback`, behind the existing haptics setting.

**T5, context menus.** Job row: Open terminal, Archive, Copy task. Chat row: Open, Delete. Draft and fact rows: the same actions as their swipe. `.contextMenu { ... }` on each row that has a swipe.

**T10, swipe parity (`Features/Assistant/FactsView.swift:238-240`, `DraftsView.swift:51`).** Facts have a swipe with no icon and no full swipe; Draft rows have none. Use `Button(role: .destructive) { ... } label: { Label("Delete", systemImage: "trash") }` with `.swipeActions(edge: .trailing, allowsFullSwipe: true)`. `FactsView.swift` is also named by open row 58.

**N6, rows (`DraftsView.swift:46-55`, `ChatView.swift:95-112`, `AssistantView.swift:161-179`).** Hand-built row stacks with manual `Divider()` lines inside cards, next to real `List` rows, with separator insets of 56 pt and 68 pt. Use one of two: a `List` with `.listStyle(.insetGrouped).listRowBackground(Theme.surface).listSectionSpacing(Theme.Space.xl)`, or `CalmCard`, which already draws hairlines. No manual dividers. Separators `.alignmentGuide(.listRowSeparatorLeading) { _ in 0 }`. (`ChatView.swift:95-112` belongs to item 86; do not edit it.)

**N7, status symbol (`AssistantView.swift:145-151`, `CapabilitiesView.swift:72`, `Components/StatusDot.swift:15-18`).** A colored 8 pt dot with a glow beside gray text is a dashboard idiom. Until the agent mark (item 91) lands, use `Image(systemName: "checkmark.circle.fill")`, `"exclamationmark.circle.fill"`, `"wifi.slash"` with `.symbolRenderingMode(.hierarchical)` and `.contentTransition(.symbolEffect(.replace))`.

**N11, one tint (`FactsView.swift:179`, `CapabilitiesView.swift:143-150`; `DraftsView.swift:365-366`).** Switches are green on About me and accent red on "What the assistant can do". Use `.tint(Theme.online)` for every `Toggle`, set once in a `ToggleStyle` or on the root of these pages; use `.calmPrimary` and `.calmPlain` button styles in place of `.bordered` and `.borderedProminent`.

**L8, icon wells (`Components/ListRow.swift:48-54`).** Every row has a 40 pt gray icon well with a semibold body-size symbol. Use a 30 pt well, radius 8 (`Theme.Radius.chip`), `.font(.system(size: 15, weight: .medium))`, `.symbolRenderingMode(.hierarchical)`, a tint per kind (jobs blue, drafts amber, facts purple, health green).

**Copy.** C4: `AssistantView.swift:166` and `DraftsView.swift:62`, "Shadow drafts" becomes "Draft replies". C6: `AssistantView.swift:274`, "Mini online · local model ready" becomes "Ready", with the detail on the Health page; the header does not name a machine. C7: `AssistantView.swift:208`, `:271` and `SessionsSheet.swift:398`: use one ellipsis character everywhere and no loading sentence once skeletons exist (the `SessionsSheet.swift` string belongs to item 88). C8: `JobsView.swift:30` names a private project of the owner as its example; use a neutral example such as "update the settings screen" (the repository is public).

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/JobsView.swift`
- `Kessik/Features/Assistant/DraftsView.swift`
- `Kessik/Features/Assistant/FactsView.swift`
- `Kessik/Features/Assistant/DeletedChatsView.swift`
- `Kessik/Features/Assistant/AssistantView.swift`
- `Kessik/Features/Assistant/CapabilitiesView.swift`
- `Kessik/Features/Assistant/HealthSheet.swift`
- `Kessik/Components/SkeletonRows.swift`
- `Kessik/Components/CalmState.swift`
- `Kessik/Components/EmptyState.swift`
- `Kessik/Components/ListRow.swift`

Large overlap with open rows. `JobsView.swift`: rows 12, 18, 67. `DraftsView.swift`: row 18. `FactsView.swift`: rows 18 and 58. `AssistantView.swift`: rows 12, 18, 63. `CapabilitiesView.swift`: row 71 (`DONE`) and row 79 (`OPEN`). `HealthSheet.swift`: row 18. Item 79 also owns `CapabilitiesView.swift`; this row waits for it or splits the file by agreement with the board runner. Do not start while any of these rows is `IN FLIGHT`. The `JobsView.swift` part waits for item 67. New test files that use Assistant code go in two lists of `project.yml` (`excludes` of `KessikTests`, `includes` of `KessikHomeTests`).

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm item 80 is `COMMITTED` and that the rows named in the overlap paragraph are not `IN FLIGHT`.
2. Read the audit findings above and every file in the list.
3. Do the shared parts first: skeleton shimmer, state transition, empty state, `ListRow` wells.
4. Apply them page by page: Drafts, Facts, Deleted chats, Assistant, Health, Capabilities. Leave `JobsView.swift` until item 67 is `COMMITTED`.
5. Add swipes, context menus, haptics, the one switch tint and the copy.
6. Do `JobsView.swift` after item 67: skeleton, empty state, the F9 sheet, the context menu, C8.
7. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out. Include each list loading, empty and loaded.

## Ask before building

Nothing.

## Not in scope, whoever asks

- The Chat page (item 86).
- The card contents of items 78 and 12.
- The agent mark that replaces the status symbol (item 91 builds it; wiring is its own later row).

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild build -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```

Green means: the test run exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, the Home build exits 0, and `check-public.sh` is clean. One xcodebuild at a time on this Mac: wait with `until ! pgrep -x xcodebuild >/dev/null; do sleep 20; done`.

Also run the app in the simulator and look at what you changed; the gate does not show motion or feel.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 1 and 5.

- Inline Undo in place of confirm dialogs: deleting a fact, a draft or a deleted chat dims the row to 0.4 in place with an outlined "Undo" capsule for 8 s, or until the next action, then the delete runs. Keep a dialog only where nothing can undo the action, and name each one in the close-out.
- Quiet success: an action's own control becomes a check with `.symbolEffect(.bounce, value:)` and `.sensoryFeedback(.success, trigger:)`; use the toast only when the control leaves the screen.
- Empty states offer to fill themselves where a verb exists (for example "Ask the assistant" on Jobs). No action that does nothing.
- Kessik Home is chat-first (owner's decision, revised 2026-12-10): the job row's context menu is Open, Copy task and Archive, then "Open the terminal" last, after a `Divider()`, and only when the job has a session.
