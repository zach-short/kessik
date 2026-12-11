# 131. Redesign the agent page and the top centre button

*Opened 2026-12-10, from the owner, with screenshots of Kessik's "What the assistant can do" sheet beside the reference app's agent page and its connectors sheet (private; do not copy their text): "also clean up the top center icon with the assistant management".*

**Model: Default (Opus 5.5). Lane BW. Waits on 126 (in flight; it owns one line of `Shell.swift`). Start on `CapabilitiesView.swift`; do the `Shell.swift` part after 126 is on main.**

## Who you are and what to read first

You are the builder of item 131 on the Kessik board. Read, in order: `Kessik/Features/Assistant/CapabilitiesView.swift` in full, `Kessik/App/Shell.swift` lines 870 to 910 (the floating top bar: the centre `FloatingButton` with `StatusMark`, which opens this sheet through `ShellRoute.statusButton`) and the `.capabilities` sheet case near line 1037, `Kessik/Components/AgentMarkStyles.swift` (the agent mark), `Kessik/Features/Assistant/HandoffCardView.swift` (`RepoLook`, read only), the `Theme` tokens, and where the capability list comes from (`AssistantModels.swift`, and home-server `agent/assistant/capabilities.py`, read only at /Users/zachshort/Developer/home-server).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data; never copy text from the owner's screenshots. Do not draw third-party brand logos; use SF Symbols in color.
- `Theme` tokens for every color, space and radius. Commit only your own files, by name. No Co-Authored-By trailer, no "Generated with". Do not edit PASSOFF.md or HANDOFF.md. Do not push.

## Why this exists

The top centre button is a plain status dot, and the sheet it opens is a wall: a huge two-line title, a privacy paragraph, and the Code jobs row followed by dozens of repo chips stacked down the right side. The reference, in our own words: the top centre button is the agent's own mark, and its page puts the mark large and centred with the agent's name under it, then one rounded group "What <name> has access to" where each row has a title, one short line, small overlapping source icons at the trailing side and a chevron; a row for something it cannot do yet shows a dashed circle with a plus. A second sheet lists sources as Recommended and Connected with a search field.

## What it builds

1. **Top centre button:** the agent mark (the existing component, in its accent color) in the round floating button, with a small status dot at its corner in the connection tone (green, amber, gray). VoiceOver keeps the connection state in its label. Tapping it opens the agent page as today.
2. **The agent page** (`CapabilitiesView`):
   - Header: the agent mark large in a round surface, centred, the name "Kessik" under it. No large title, no paragraph.
   - One quiet line under the header with the connection and local model state (today's "The Mac answers" and "Local models: ..." merged into one line with a colored dot).
   - Section "What Kessik has access to": one rounded group, one row per capability the mini reports. Each row: the title, one short line (the mini's text, cut to one line if needed), trailing source icons (up to three overlapping circles, SF Symbols in color: mail sources as envelopes, calendar as a calendar, iCloud as a cloud, code as a terminal), and a chevron to the detail page.
   - Rows for what the agent never does, shown as fixed phone rows with the dashed plus circle and a plain line: "Payments: never pays for you" and "Passwords: never signs in for you". Not tappable to connect; a tap shows the one-line reason.
   - The Code jobs row shows a count ("14 projects") in place of chips. Its detail page lists the projects as rows with `RepoLook` icons and colors, searchable.
   - The proactive section stays below the group as its own quiet section.
   - The detail page (`CapabilityDetail`) keeps its sections and uses the same row style.
3. **The privacy text:** replace the current paragraph with one short line under the access group, true to the owner's current policy (library `me.md` "Data and models" is private; write only the public rule): "Health records, passwords and messages stay on your Mac mini." Nothing that names a person.

## What is fixed

- No change to what the agent may do, the levels, or any approval path. No home-server change.
- The capability data still comes from the mini; unknown capability ids still show, with a generic icon.
- Dark and light both look right; AX5 type does not clip; VoiceOver reads each row as title, line, sources, button.

## Files it owns

Kessik/Features/Assistant/CapabilitiesView.swift, Kessik/Components/AgentMarkStyles.swift, Kessik/App/Shell.swift (the centre button only, after 126 lands), KessikTests/CapabilitiesTests.swift (new or existing)

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. The agent page and its detail page.
3. Merge main. When item 126 is on main, the top centre button. If it is not, report and say this step is owed.
4. Screenshots: dark and light, default and AX5: the top bar, the agent page, the Code jobs detail. Save as `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-131-*.png`, look at each, and fix anything crowded or gray-on-gray before you report.

## Not in scope, whoever asks

- A connectors sheet that connects new services (the mini has no connect verb). Any home-server file. The drawer (item 130).

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: the first exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; the second exits 0; the check is clean. Append `## Close-out, <date>` to this file with the screenshot paths.

## Close-out, 2026-12-11

Built on branch `row-131-build` (Opus 5.5, matches the header). Not merged, not pushed.

Done:
- `CapabilitiesView.swift`: the agent mark large and centred in a round surface, "Kessik" under it, no large title, no paragraph. One status line (connection sentence plus the local models in a few words, with the tone dot; "Open Sessions" when there is a problem). Section "What Kessik has access to": one group, one row per capability from the mini with title, one line (wraps at accessibility sizes), up to three overlapping source icons (envelopes per mail account, a cloud for iCloud, a calendar, a terminal for code, a generic grid for an unknown id) and a chevron. A row that is not built yet shows the dashed plus circle. Fixed rows "Payments: Never pays for you" and "Passwords: Never signs in for you" with the dashed plus; a tap shows the mini's own line for that id (fallback "No tool for this exists."). The mini's payments and sign-in rows are hidden behind the fixed rows unless they report drift. The privacy line is "Health records, passwords and messages stay on your Mac mini." The proactive section stays below. VoiceOver reads each row as title, line, sources, button.
- The row that carries repos shows "N projects" in place of chips; its detail page lists the projects with `RepoLook` icons and colors and a search field. The mini attaches the repos to the "Boards and repos" row (id `boards`), not to "Code jobs", so the count shows there. The phone does not move data between rows.
- `CapabilityDetail` keeps its sections in the same row style; account rows carry their source icon.
- A Debug-only `-KessikSampleCapabilities` launch argument gives a generic sample table for simulator screenshots.
- `KessikTests/CapabilitiesTests.swift`: 7 tests. `project.yml` lists it in the Kessik Home test target (outside the owned list, two lines, required because the page is Kessik Home only).

Gates: Kessik exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home exits 0 (216 tests, 0 failures); `scripts/check-public.sh` clean. The chevron alignment fix came after the gates and was checked with a Kessik Home build.

Screenshots (dark, default size):
- /private/tmp/claude-503/s/573776725330/scratchpad/shots/row-131-page-dark.png
- /private/tmp/claude-503/s/573776725330/scratchpad/shots/row-131-page-lower-dark.png

Owed:
- The top centre button in `Shell.swift`: item 126 was not on main when the page was done.
- The light and AX5 screenshots, the top bar, and the projects detail: the shared simulator stalled on installs, then another session took over the same app.

Page part landed 2026-12-11, no audit (UI row, owner direction). Owed: the Shell.swift centre button after item 126; screenshots light, AX5, top bar and projects page.

## Page part landed, 2026-12-11

The agent page landed on main (fast-forward to 2521cf7) with no audit: UI row, owner direction. Gates on that tree: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, Kessik Home exit 0 (223 tests, 1 skipped), check-public clean. The row stays IN FLIGHT for the Shell.swift centre button, which waits on item 126, and for the light, AX5, top bar and projects screenshots.

## Close-out, centre button and Tasks badge, 2026-12-11

Built after item 126 landed (main at 32e2a86, merged as a fast-forward).

- `Shell.swift`, the centre button: the agent mark (the stored style for Everything, in the accent color, still) with a 9 pt dot at its lower corner in the connection tone. Kessik Home reads "Kessik, <connection state>"; the public edition keeps "Connection, <connection state>" (`ShellStatusTone.centreLabel`). A tap still opens the agent page.
- `Shell.swift`, the Tasks tab badge: `ShellTaskBadge` counts the jobs with status "waiting" through `TaskItem(job:)`, the same way the chat reads them. The shell reads the jobs list only while the Mac answers and the app is active, again when the connection, the tab or the app phase changes; it never starts a login. The count goes to `PillTab` (iOS 17 and 18) and to the `SystemTabShell` badge (iOS 26). With `-KessikSampleTasks` it uses the sample jobs.
- `CapabilitiesTests.swift`: 2 more tests (the badge count, the centre label).
- `ChatDrawer.swift` and `TasksView.swift` are not edited.

Gates: Kessik exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home exits 0 (247 tests, 0 failures); `scripts/check-public.sh` clean.

Screenshot: /private/tmp/claude-503/s/573776725330/scratchpad/shots/row-131-topbar-dark.png (the agent mark with the amber dot, the Tasks badge "1").

Still owed: light, AX5 and projects page screenshots. Other sessions replaced the app and changed the text size on the shared simulator during each attempt.

## Sign-off, 2026-12-11

Centre button and Tasks badge landed by fast-forward to d259ab3, no audit (UI row, owner direction). Gates on that tree: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, Kessik Home exit 0 (247 tests, 1 skipped), check-public clean. The light, AX5 and projects page screenshots are dropped: the owner reviews UI rows on the phone.
