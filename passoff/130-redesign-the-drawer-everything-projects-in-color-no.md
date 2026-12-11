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

## Close-out, 2026-12-11

Builder Opus 5.5 (the item asks for Default; they match). Branch `row-130-build`: 4abceb8 (the redesign), 87f6318 (the AX5 layout), then a merge of main (item 122 landed). Item 126 was not on main, so step 3 (projects) is owed.

### What changed

- `ChatDrawer.swift`: the drawer is rebuilt. Header: the agent mark (`AgentMark`, standard style, still pose) in a 40 pt accent circle, "Kessik" in the headline style, and under it the status line with a colored dot (`ChatList.statusColor`: green online, amber model loading or failed, gray offline) and `statusText`; the repo-list link stays. A thin divider. The Everything row: raised fill, the stacked-layers icon in the accent, "Everything" and "Your one chat". Places: Shadow drafts (blue), About me (purple), Sessions (green), each icon in a small tinted rounded square (`DrawerIcon`, `DrawerTint`; the blue, purple, pink, orange and gold come from `RepoLook.palette`, green and red from `Theme`). More keeps its chevron and holds Server health, Remote, Send digest, Earlier chats and Recently deleted. One round Settings button at the bottom left. At the accessibility sizes each icon sits above its text, so a word is never broken.
- Removed: Recents, Select and its bulk actions, the search pill and the pen. `ChatList.toggleAll` and `allSelected` had no caller left and are retired with their test.
- `ChatTabState.openPrimary`: the Everything row's rule. Until the mini keeps one primary thread (phase 2), it is the newest chat that is not being deleted, or a new empty chat when there is none. Pushed pages close; the chat on screen keeps its screen when it is that chat.
- `EarlierChatsView.swift` (new): a sheet from More with the old chats, newest first, a title search, the spinner and dot marks, a tap that shows the chat in the Chat tab, and a swipe or context-menu Delete through `ChatList.delete` (Undo toast included), so `beginDelete`, `endDelete` and `aimSend` keep their callers. It is a sheet because a new pushed route would need `AssistantView.swift` and `ChatView.swift` (item 126's files).
- Tests: `KessikTests/ChatTabTests.swift` (class `ChatDrawerTests`, because `AssistantTests.swift` already has a `ChatTabTests` class): Everything shows the newest chat and closes pushed pages, keeps the chat on screen, keeps the empty chat and gives another Mac its own, skips a chat being deleted (and a send then lands in the shown chat), and the three places have three colors.

### Files outside the owned list

- `project.yml`: two lines, the new test file in the `KessikTests` excludes and the `KessikHomeTests` includes (the repo's rule for a Home-only test file).
- `KessikTests/AssistantTests.swift`: the Select all test removed with the two retired helpers.

### Gates (on the tree merged with main)

- `xcodegen generate`: ok.
- `xcodebuild test -scheme Kessik`: exit 65, Executed 485 tests, with 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`, the known one); its KessikHomeTests run Executed 220 tests, 1 skipped, 0 failures.
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, Executed 220 tests, with 1 test skipped and 0 failures.
- `scripts/check-public.sh`: exit 0, clean (generic half only; no personal word list in a worktree).

### Screenshots

In `/private/tmp/claude-503/s/573776725330/scratchpad/shots/`: `row-130-dark-default.png`, `row-130-light-default.png`, `row-130-dark-default-more.png`, `row-130-light-default-more.png`, `row-130-dark-ax5.png`, `row-130-light-ax5-more.png`. All with no Mac (gray dot, "Add your Mac in Settings"). Taken on a private simulator made for this row and deleted after, because other sessions' tests held the shared iPhone 17 the whole time; a temporary launch hook opened the drawer and is not in the commits. The first AX5 shots showed a cut status line and "Every-thing" broken; 87f6318 fixed both, and the shots were taken again.

Not seen: a real Mac (status colors other than gray, Earlier chats with chats, delete with Undo there), VoiceOver, iOS 17 and 18. The projects shots (three and none) wait on step 3.

### Owed

- Step 3, the projects: one row per repo the drawer syncs (`ChatList.syncRepos` parses them but does not keep them yet), joined to Everything by a thin tree line, the `RepoLook` icon and color, at most 8 then "All projects", a tap that opens Tasks filtered to that repo (item 126's filter, plus the smallest hook in `TasksView.swift` if needed). Needs 126 on main; then the shots with three projects and with none.
- The old chats are read only on the mini only after phase 2 (HS 218); on the phone, a chat opened from Earlier chats can still take a send. Item 127 owns the chat view.

Drawer landed 2026-12-11 without step 3, no audit (UI row, owner direction). Owed: step 3 the projects after item 126.

## Close-out, step 3, 2026-12-11

Built after item 126 landed (main merged at 32e2a86 and later). Commit 80290d2 on `row-130-build`.

- `ChatDrawer.swift`: `ChatList.repos` keeps the repo names that `syncRepos` reads (sorted without case; `ChatList.repoNames`). Under the Everything row, one row per repo with its `RepoLook` icon and color, hung on a thin tree line (`TreeBranch`, `Theme.textQuaternary`) that starts under the Everything icon. At most 8 (`ChatList.drawerProjects`), then "All projects". A tap sets `ChatList.tasksGroup` (`TasksGroupRequest`), closes the drawer and switches to Tasks through `openAgentTarget(.tab(.tasks))`, the route the chat's "Show tasks" uses, so `Shell.swift` is not touched. With no repos, the drawer shows no project rows.
- `TasksView.swift` (the hook, 9 lines): reads `ChatList` from the environment; on a request it sets its group filter to the repo (nil for "All projects"), switches to All for a repo so its older tasks show too, and clears the request. A SwiftUI menu cannot be opened from code, so "All projects" shows every project in place of opening the filter menu.
- Tests in `ChatTabTests.swift`: the repo names sorted, eight then "All projects", and each request is new.
- The repo list is not saved between launches. It fills when the drawer opens and the Mac login is open, as the repo sync works today.

Gates: `xcodegen generate` ok. `xcodebuild test -scheme Kessik`: exit 65, Executed 485 tests, with 1 failure (`ImageUploadTests.testOtherImagesBecomeJPEG`). `xcodebuild test -scheme 'Kessik Home'`: exit 0, Executed 248 tests, with 1 test skipped and 0 failures. `scripts/check-public.sh`: exit 0, clean (generic half).

Screenshots in `/private/tmp/claude-503/s/573776725330/scratchpad/shots/`: `row-130-projects-dark-default.png`, `row-130-projects-light-default.png`, `row-130-projects-dark-ax5.png`, `row-130-projects-light-ax5.png` (three fixture repos: home-server, kessik, sandbox), `row-130-noprojects-dark-default.png`, `row-130-noprojects-light-default.png`. Taken on a private simulator, deleted after, with a temporary launch hook that is not committed. The first shots showed the tree line too faint in dark (`Theme.stroke`); it now uses `Theme.textQuaternary`. At AX5, "home-server" breaks at its hyphen only.

Not seen: a tap on a project on screen (the simulator here takes no taps; the hook is covered by reading and the request test), nine or more repos on screen, a real Mac's repo list.

## Sign-off, 2026-12-11

Step 3 (the projects) landed by fast-forward to 98fdebf, no audit (UI row, owner direction). Gates on that tree: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, Kessik Home exit 0 (250 tests, 1 skipped), check-public clean. Open: a tap on a project is checked by reading only; the repo list is not saved between launches.
