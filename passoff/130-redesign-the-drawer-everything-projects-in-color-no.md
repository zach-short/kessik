# 130. Redesign the drawer: Everything, projects in color, no Recents and no pen

*Opened 2026-12-10, from the owner, with a screenshot of the reference drawer beside Kessik's (private; do not copy its text): "clean up the ui on the side bar on kessik. there still is no color coding and the ui generally looks bad."*

**Model: Default (Opus 5.5). Lane BV. Waits on 126 (in flight; merge main before the gates so its Tasks filter is there).**

## Who you are and what to read first

You are the builder of item 130 on the Kessik board. Read, in order: `docs/design/primary-thread-and-task-threads-2026-12-10.md` sections 3.3 and 15 (the owner's decisions: one primary thread, no pen, no title, no menu, channels are groups and filters in Tasks), `Kessik/Features/Assistant/ChatDrawer.swift` in full (the drawer of item 110 and its guards), `Kessik/Components/Drawer.swift`, `Kessik/Features/Assistant/HandoffCardView.swift` (`RepoLook`, read only), `Kessik/Components/AgentMarkStyles.swift` (the agent mark), the `Theme` tokens, and `Kessik/App/Shell.swift` (how the drawer opens places and tabs, read only unless step 5 needs one line).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data; never copy text from the owner's screenshots.
- `Theme` tokens for every color, space and radius. Commit only your own files, by name. No Co-Authored-By trailer, no "Generated with" line. Do not edit PASSOFF.md or HANDOFF.md. Do not push.

## Why this exists

The drawer today is a plain list: a big title, four gray places, Recents with Select, Recently deleted, and a search pill and pen at the bottom. Nothing has color, and the chat list contradicts the owner's one-thread decision. The reference drawer the owner prefers, described in our own words: a small header with the app's mark in its accent circle and the app name beside it, a thin divider; then the primary thread as a highlighted rounded row with a colored stacked-layers icon, its name and a short subtitle; under it, joined by a thin tree line, one row per project with its own colored icon; then a quiet "New ..." row with a plus; and a single round button at the bottom left. Calm, spacious, every row has a colored icon.

## What it builds

1. **Header:** the agent mark in its accent circle (the existing mark component), "Kessik" beside it in the headline style, and under the name a small status line with a colored dot (green online, amber local model loading, gray offline) as `ChatList.statusText` gives today. A thin divider below. No large title.
2. **Everything row:** a rounded, filled row (the selected state, `Theme` surface raised), a stacked-layers icon in the accent color, "Everything" and the subtitle "Your one chat". A tap closes the drawer and shows the primary thread.
3. **Projects:** one row per repo the phone knows (the repos the drawer already syncs), joined to the Everything row by a thin tree line, each with the `RepoLook` icon and color for that repo. A tap closes the drawer and opens the Tasks tab filtered to that repo (item 126's filter; if the filter cannot be set from outside, add the smallest hook to `TasksView` and name it). Under them a quiet "New project" row is not built: projects come from the Mac's repos. Show at most 8, then "All projects" opens the Tasks filter menu.
4. **Places:** Shadow drafts, About me and Sessions stay, as quieter rows below the projects, each with its own colored icon (pick from `Theme`: drafts blue, about me purple, sessions green; or the nearest tokens) inside a small rounded tinted square, the way the reference colors its icons. More stays with its chevron. Earlier chats and Recently deleted move under More, read only, as decided in the scope.
5. **Removed:** Recents, Select and its bulk actions, the search pill, and the pen. Keep the code paths item 110 guards (`ChatTabState.aimSend`, `beginDelete`, `endDelete`) working for the Earlier chats screen under More, or retire them only where no caller is left, with tests updated.
6. **Bottom:** one round button at the bottom left that opens Settings (the profile button today). Nothing else at the bottom.

## What is fixed

- No approval, signing or job path changes. No home-server change.
- The drawer moves and sizes as `Drawer` does today.
- Dark and light both look right; large type (AX5) does not clip; VoiceOver reads each row with its name and role.

## Files it owns

Kessik/Features/Assistant/ChatDrawer.swift, Kessik/Features/Assistant/EarlierChatsView.swift (new), Kessik/Features/Assistant/TasksView.swift (only the filter hook, after 126 lands), KessikTests/ChatTabTests.swift

It never runs at the same time as 127 (same drawer). Item 127 now builds only the chat view side (paging, no title, no menu) and waits on this item.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Merge main. If item 126 is not on main yet, build steps 1, 2, 4, 5 and 6 first and do step 3 last.
3. Build, then take screenshots: dark and light, default size and AX5, with three projects and with none. Save them as `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-130-*.png` and look at each one. Fix anything crowded, clipped or gray-on-gray before you report.

## Not in scope, whoever asks

- The chat view (item 127). Channels as their own chats (decided: no). New project creation. Any home-server file.

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: the first exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; the second exits 0; the check is clean. Append `## Close-out, <date>` to this file with the screenshot paths.
