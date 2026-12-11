# UI verification: find motion, layout and alignment bugs by machine (2026-12-11)

Scope only. This document builds nothing and changes no Swift code. It designs an automated, in-depth check of the Kessik iOS app's motion, layout and pixel alignment, so that Sonnet and Haiku agents find this class of bug, and compare the app with the prototype and with the reference app, without the owner testing by hand.

## Why

The owner finds bugs on the phone that screenshots miss. Four from 2026-12-11:

1. After a scroll to the bottom of the chat, a pull past the end and a release, the bounce back made the collapsed chat box pop back up.
2. A small flick in the chat jumped all the way to the last message: a move of the chat box called `scrollTo` on every change (`ChatView.swift`, `.onChange(of: boxOverlap) { scrollDown(proxy) }`).
3. The minimized chat box sat 4 pt above the round buttons.
4. The Sessions button stayed on its own side when the tab bar collapsed.

All four are fixed or being fixed. The point of this design is that a machine finds the next one. The owner's words: find and fix these "even if you need control of the mac and running my phone on phone mirror", and "in depth and also catch things like the pixels not aligning on the message boxes, comparing the app to [the reference app] and the prototype. if we need to build out the prototype more for this we can."

## How this was checked

- Code read at `main` commit `db2ab6a`: `Kessik/App/SystemTabShell.swift` (the iOS 26 shell, `TabBarMinimizer`), `Kessik/Components/PillTabBar.swift` (`BottomBarMetrics`), `Kessik/Features/Assistant/ChatView.swift` (scroll and `Bubble`), `Kessik/Security/AppLock.swift`, `Kessik/App/KessikApp.swift`, `Kessik/Theme/Theme.swift`, `project.yml`, `scripts/check-public.sh`, `scripts/store-shots.sh`, and every reader of a `-KessikSample` argument.
- Design docs read first: `polish-audit-2026-12-10.md`, `reference-observation-2026-12-10.md`, `duet-gap-2026-12-10.md`.
- The prototype (the owner's Design artifact "Kessik prototype", `Main.dc.html`, `Marks.dc.html`, `Changelog.dc.html`, `canvas.json`) was read as data.
- The owner's private observation folder of the reference app was read for behavior and measurable properties only. Nothing from it is copied here: no names, no content, no visuals. The reference app is called "the reference" below, as in `reference-observation-2026-12-10.md`.
- APIs. Context7 was not available in this session, so no live documentation was read. Every XCTest and XCUITest API named here was checked against the SDK headers of the installed Xcode (`XCUIAutomation.framework/Headers` and `XCTest.framework/Headers` in the iPhoneOS platform): `XCUIElement.frame`, `isHittable`, `swipeUp(velocity:)` and `swipeDown(velocity:)` on `XCUIElement` (the `XCUICoordinate` swipes are unavailable on iOS), `XCUICoordinate.press(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)`, `XCUIGestureVelocity` (`.slow`, `.default`, `.fast`), `pinch(withScale:velocity:)`, `typeText`, `XCUIDevice.orientation`, `XCUIDevice.appearance` (iOS 15), `XCUIScreenshot`, `XCUIApplication.performAccessibilityAudit(for:)` with the types `contrast`, `elementDetection`, `hitRegion`, `sufficientElementDescription`, `dynamicType`, `textClipped`, `trait`, `action`, `parentChild`, and `XCTHitchMetric` and `XCTOSSignpostMetric.scrollingAndDecelerationMetric`.
- Tools checked from their own usage text: `xcrun simctl io <device> recordVideo [--codec=h264|hevc] [--mask=] [--force] <file>` and `screenshot`, `xcrun simctl ui <device> appearance|increase_contrast|content_size`, `xcrun simctl status_bar`, `xcrun simctl get_app_container`, and `xcrun xcresulttool export attachments --path --output-path [--test-id] [--only-failures]` (writes a `manifest.json`).
- Installed: `sips`, Chrome (headless, used by `store-shots.sh`), `/usr/bin/python3` without PIL. Not installed: ffmpeg, ImageMagick.
- Experiments: none ran. One `xcodebuild -version` call was queued behind two runs by `wk` and was left waiting, so no claim here rests on a build or a test run. The claims that need one are listed in "Not verified" and row 146 settles them first.

## 0. What the four bugs teach

Each bug was a correct layout in the end state of one gesture and a wrong one in the motion or in the state logic around it. A screenshot of a resting screen shows only bug 3 and bug 4.

| Bug | What went wrong | What finds it |
|---|---|---|
| 1. Bounce pops the box back | `onScrollPhaseChange` counts the deceleration phase as the user's scroll, so the rubber band's return (offset falls from past the end back to the end) reads as a scroll up of more than `TabBarMinimizer.travel` (6 pt) and expands the bar | A settled-state assert after pull and release (layer a), and a state trace that shows a minimizer change while the offset is past the end (layer b) |
| 2. Small flick jumps to the end | A change of the box's measured top changes `boxOverlap`, and every change calls `scrollTo(last)` | A settled assert that the first visible message moved less than the flick's travel (layer a), and a trace that counts programmatic scrolls during a user scroll (layer b) |
| 3. Box 4 pt above the round buttons | The box's own `Theme.Space.xs` bottom padding was not in the drop | A centerline check of the box and the minimized tab (layer c) |
| 4. Sessions button on its own side | The corner button did not fold away with the tabs | A frame and existence check after the collapse (layer a) |

The general lesson: test the state machine with recorded offsets, test the settled frames after every gesture, and look at the motion between them.

## 1. Layers of verification

There are three sources of truth, and each layer reads one or more of them:

- **Accessibility frames** (`XCUIElement.frame`, in points, screen space): where each tagged element is laid out. Exact, cheap after the motion settles.
- **The in-app trace** (new, DEBUG only): per display frame, the values the shell and the chat decide with: scroll offset, scroll phase, `TabBarMinimizer.minimized`, the box's drop, keyboard state, and every programmatic `scrollTo` with a tag for its caller.
- **Pixels**: `XCUIScreen.main.screenshot()` at rest, and `simctl io recordVideo` during motion.

A caution that shapes the design: the shell moves the chat box with `.visualEffect { content.offset(y: down) }`, which draws it lower but measures it in place. It is not known whether the accessibility frame follows that drawn offset (see "Not verified"). Until row 146 settles it, every bar position is checked from pixels as well as from frames, and a frame check alone never passes a bar case.

### 1a. Gesture scenarios with settled-frame asserts (XCUITest)

What it catches: wrong end states after a gesture, missing or extra elements, wrong hit testing, state flips (bugs 1, 2 and 4).

- Gestures:
  - Slow drag: `coordinate.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)`.
  - Pull past an end and hold: the same call with `thenHoldForDuration: 0.5`, starting from the bottom (or top) of the content, then let go.
  - Flick: the same call with `.fast` and a short travel (60 to 120 pt), or `element.swipeUp(velocity: .fast)` for a long fling.
  - Release with no velocity: a drag with `thenHoldForDuration: 0.3` before the lift, so the scroll view does not decelerate.
  - Taps, long presses (`press(forDuration: 0.6)`), `typeText`, rotation (`XCUIDevice.shared.orientation`), appearance (`XCUIDevice.shared.appearance`).
- Settle rule: after each gesture, read the watched frames every 50 ms until three reads in a row agree within 0.25 pt, with a 2 s limit. Hitting the limit is a failure of its own ("did not settle"), because a view that keeps moving is a bug.
- Then assert: frames against rules (section 2), the in-app state element (section 3.4), and the trace's counts (layer b).
- Environment per case: launch arguments for the fixture and the test mode, `-UIPreferredContentSizeCategoryName <category>` for Dynamic Type (or `simctl ui content_size`), `simctl ui appearance` or `XCUIDevice.appearance` for light and dark, `simctl ui increase_contrast` for contrast, and a DEBUG flag `-KessikUITestReduceMotion` that sets `.environment(\.accessibilityReduceMotion, true)` at the root. `simctl ui` has no reduce motion option, and the flag reaches only SwiftUI views that read the environment, not UIKit code that reads `UIAccessibility.isReduceMotionEnabled`; the device pass (1f) covers the rest.
- Each screen also gets one `performAccessibilityAudit(for: [.dynamicType, .textClipped, .hitRegion, .contrast])` run at the default size and at AX5. It is cheap and finds clipped text and small targets.

### 1b. Sampled motion

What it catches: pops, jitter, wrong direction moves, a second move after the motion ends, animations with the wrong length.

Three ways were weighed:

| Way | Verdict |
|---|---|
| Poll `XCUIElement.frame` during the animation | Rejected as the main tool. Each read takes an accessibility snapshot of the app over IPC, which is far slower than one display frame (exact cost not measured), so a 0.3 s animation gives a few samples at best. Kept for the settle rule only |
| The in-app trace | Chosen for state. It sees every display frame and reads the values that decide motion. It cannot see where things are drawn |
| `xcrun simctl io booted recordVideo --codec h264` and frame extraction | Chosen for pixels. It sees what is drawn, at the simulator's frame rate |

Decision: both the trace and the video, joined by wall-clock time.

- **The trace** (`Kessik/Testing/MotionTrace.swift`, DEBUG and test mode only): a `CADisplayLink` callback appends one JSON line per display frame while a case runs: `t` (wall clock, ms), `offset`, `phase`, `minimized`, `drop`, `keyboard`, `selection`, and events (`scrollTo` with a caller tag, minimizer changes, sheet presents). It writes to `tmp/ui-trace/<case>.jsonl` in the app's data container; the case name comes from the launch environment `KESSIK_UI_CASE`. The runner copies the files out with `xcrun simctl get_app_container booted <bundle id> data`.
- **Trace rules** (examples; section 2 has the full list): zero `scrollTo` events while `phase` is `interacting` or `decelerating`; at most one minimizer change per gesture; no minimizer change while `offset` is past either end of the content (the rubber band); no change of `drop` without a change of `minimized` or `keyboard`.
- **The video**: the runner starts `recordVideo` before the motion suite and stops it with SIGINT after. The test writes each case's start and end wall-clock times as an attachment, and the runner logs the wall-clock time at which recording started, so each case's clip is found with a margin of plus or minus 0.5 s. The motion suite runs alone (`-only-testing`) so one recording covers it.
- **Frame extraction and analysis**: a small macOS Swift package, `Tools/UIVerify`, uses AVFoundation (`AVAssetReader`, every frame with its presentation time) and CoreGraphics. No install is needed. ffmpeg is not needed and is not installed; if a later row wants it, `brew install ffmpeg` is the fallback. Python is not used for images (no PIL on the Mac).
- **Edge tracking**: for each tracked object the case names a probe: a column band (x range in pixels) and a search window (y range), and UIVerify finds the strongest horizontal luminance edge in the band per frame. That gives a curve `y(t)` for the box's top edge, the tab bar's top edge, a message's bottom edge, a sheet's top edge. The same with a row band gives `x(t)` for a page that slides in.
- **Motion rules** on a curve:
  - Direction: during one expected transition the curve moves one way. A reversal larger than 2 px is a failure, except the overshoot a spring allows (`Theme.Motion.settle` has bounce 0.18, so overshoot up to 20 percent of the travel).
  - Pop: no step between two frames larger than 40 percent of the total travel, unless the case says the change is instant (Reduce Motion).
  - Length: the transition's duration (first to last frame that moves more than 1 px) within the case's range, for example 0.15 to 0.45 s for `Theme.Motion.standard` (snappy 0.3 s).
  - Rest: no movement larger than 1 px in the 1.0 s after the transition ends. Bug 1 fails this rule.
  - Agreement: the last frame's edge matches the settled frame from layer (a) within 1 px.
- **Hitches**: `XCTHitchMetric` and `XCTOSSignpostMetric.scrollingAndDecelerationMetric` with `measure(metrics:)` can report hitch time during a scroll. Simulator timing is not the phone's, so these run only on the device pass (1f) and are reported, not gated.
- Limits: the simulator video frame rate and whether it drops frames under load were not measured (row 146). A pop shorter than one recorded frame is not seen; the trace still sees the state change that causes it.

### 1c. Pixel and alignment checks

What it catches: misaligned bars (bug 3), uneven padding, bubbles off the pixel grid, wrong radii, wrong gaps, drift between builds.

- **Frame relations** from identifiers (section 3.4), with tolerance 0.5 pt unless a case says otherwise:
  - shared centerline: `abs(a.midY - b.midY) <= 0.5`;
  - shared edge: `abs(a.minX - b.minX) <= 0.5`, and so on;
  - equal heights or widths, for example the two buttons of a card;
  - gap equal to a token: `b.minY - a.maxY == Theme.Space.s` within 0.5;
  - inside: a text frame inside its bubble with insets of `Theme.Space.m` horizontal and `Theme.Space.s` vertical;
  - on the pixel grid: for the bars, bubbles and cards, each edge times the screen scale (3 on iPhone 17) is within 0.05 of a whole number. A fractional edge draws a soft line. This is a warning, not a failure, until Opus sets which elements must be on the grid.
- **Text baselines**: accessibility frames do not carry a baseline. A DEBUG geometry probe in the app (`.uiProbe("id")`, test mode only) records a view's frame in global space and, for text, its first and last baseline through an `alignmentGuide(.firstTextBaseline)` closure that reads the `ViewDimensions`, and exposes them through the trace. Uses: a send button's glyph centered on the first line of a one-line field, a bubble's text baseline at the same inset in every one-line bubble, a row title and its trailing value on one baseline.
- **Radii and fills**: from the screenshot. UIVerify samples the corner of a known frame and fits the arc's radius within 1 pt, and reads the fill color inside the frame against `Theme` in the current appearance (within 3 counts per channel).
- **Snapshot diffs**: each case saves a screenshot at rest as an `XCTAttachment`. UIVerify compares it with the approved baseline of the same case, fixture, size and appearance: a pixel differs when a channel differs by more than 8 counts; the case reports the count, the bounding boxes of changed regions, and a diff image (changes in red over a dimmed copy). Masks: the status bar (fixed with `simctl status_bar booted override --time 9:41 --batteryLevel 100 --batteryState charged --wifiBars 3`), the text caret, the animated agent marks, and relative times. Over 0.1 percent of pixels changed is "needs review", not a failure: Haiku cannot tell a fix from a regression (section 4).
- **Frame baselines**: besides pixels, each case stores the frames of its tagged elements as JSON. A frame that moves by more than 0.5 pt from its baseline is reported with the element's name, which says what moved far better than a pixel diff does.

### 1d. Comparison against the prototype

What it catches: drift from the agreed design in sizes, gaps, radii and motion timing.

The prototype is one 390 by 844 pt board, dark only, with an interactive state held in a script. What it defines, read from `Main.dc.html`:

| Metric | Prototype | App today | Note |
|---|---|---|---|
| Tab bar height | 58, radius 29, inner padding 4 | `BottomBarMetrics.height` 58, inset 6 | Inset differs |
| Chat box height | min 56, radius 28, padding 6 | 58 (owner, 2026-12-11: same as the tab bar) | Deliberate |
| Bars' side margin | 12 | `BottomBarMetrics.side` = `Theme.Space.l` 16 | Owner to confirm (Opus rules) |
| Gap, box over tab bar | 10 (box bottom 96, bar bottom 28, bar 58) | `Theme.Space.s` 8 | Differs |
| Minimized: box leading | 80 = 12 + 58 + 10 | side + 58 + 8 | Same rule, other tokens |
| Minimized: box bottom | 29, so the 56 pt box is centered on the 58 pt round button | box drop includes `Theme.Space.xs` so the box sits on the buttons' line | The centerline rule is the same |
| Bars' motion | `all .32s cubic-bezier(.2,.9,.25,1)` | `Theme.Motion.standard` (snappy 0.3 s) | Compare duration only |
| Minimize rule | per scroll event: down more than 6 past 40 minimizes; up more than 6 expands | `TabBarMinimizer`: travel 6, top zone 40, settle 24, runs per direction | The prototype has no rubber band handling, so it would show bug 1 on a phone too |
| Sessions corner button | 58 round; hidden in the current board state | 58 round, trailing, folds when minimized (item 138) | Prototype lags the app |
| Top buttons | 46 round at top 50, sides 16 | see `Shell.swift` | Measure |
| Content padding | 16 sides, 108 top, 190 bottom | 16 sides | Bottom differs by design (the list takes the box's room) |
| Own bubble | max width 80 percent, padding 10 by 14, radii 20 20 6 20, accent at 36 percent | `Bubble`: max width = width less 56, padding 8 by 12, radius 18 even, `surfaceRaised` | Differs in every value |
| Assistant reply | a bubble, white at 6 percent, padding 12 by 14, radius 20 | plain text, no bubble (chat layout 3) | Deliberate |
| Message appear | grow 0.38 s from scale 0.86 and blur 4 (assistant, top left); 0.25 s (own, bottom right) | none yet (row 86 plans it) | Future rule |
| Sheets | rise from 40 pt below over 0.3 s; radius 28 top | system sheets | Compare radius and detent only |
| Drawer | stage moves 290 and scales to 0.92 over 0.42 s, radius 34 | `Drawer.swift` | Measure |
| Press | scale 0.95 over 0.12 s | `PressStyle` | Measure |
| Task row | min height 52, circle 22 | `TaskLine` | Measure |

The comparison is not "make every number equal". Opus writes a metric sheet, `docs/design/ui-metrics.md`, and its machine copy `UITests/Expectations/metrics.json`: per metric the prototype value, the app's expected value, and a status: `match`, `deliberate` (with the owner's decision it rests on), or `open` (a question for the owner). Only `match` and `deliberate` metrics are checked; a measured value that differs from the expected value fails, whatever the prototype says.

Width: the prototype is 390 pt wide and the test phone (iPhone 17) is 402 pt. Fixed sizes (heights, paddings, radii, gaps) compare in points as they are. Sizes that follow the width (percent widths, the box's width) compare as the same rule at 402.

Pixel comparison with the prototype: headless Chrome already renders design HTML to PNG in `scripts/store-shots.sh`. The same call at `--window-size=402,874 --force-device-scale-factor=3` renders a prototype state at the phone's size, and UIVerify overlays it on the app's screenshot of the same state as a contact sheet for Opus and the owner. This is for review, never a pass or fail: fonts, glass and content differ.

What the prototype lacks for this, and the build-out that row 153 proposes:

1. States reachable from a URL. Today a state needs clicks. A query such as `?tab=tasks&min=1&overlay=sessions&kb=1` lets headless Chrome render every state.
2. A 402 by 874 frame with the iPhone 17 safe areas (top 62, bottom 34, not verified) beside the 390 by 844 board.
3. A long chat (40 messages of mixed length, a code block, a list, a task link, a card) so that scroll, minimize and bubble rhythm can be compared.
4. The keyboard up: the box over a keyboard of the system height, the tab bar and the corner button hidden.
5. The Sessions corner button in the shown state, as the app has it since item 138.
6. Light mode, and the bars and a bubble at AX3 and AX5 text sizes.
7. The thread cover open from a task link (the board has a `zoom` keyframe in the task sheet, not the full thread).
8. Settings: `openSettings` closes the overlay today; no settings screen exists.
9. Empty and error states for Chat, Tasks and Sessions.
10. Motion rules written as numbers in the board's change log: durations, curves and the minimize rule, so the metric sheet cites one place.

### 1e. Comparison against the reference app

What it catches: behavior gaps the owner cares about, and gross proportion differences. It is a rule check, never a pixel check: Kessik copies no visuals from the reference.

From the owner's notes and shots, behavior rules that can be checked in Kessik (generic, no content):

1. Reading collapses the tab bar to one round button with the box on the same line. Kessik rule: collapse on a scroll down, expand only on a scroll up or a tap, never on a timer (the owner's "do better" list).
2. A small scroll up from the bottom shows a round "jump to bottom" control above the box, at the trailing side.
3. After a send, the new own bubble sits low, just above the box, and the box is empty in the same frame.
4. A reply lands as one block (row 86 adds the grow from the thinking bubble).
5. A long draft turns the box into two rows: text on top, controls below. The box grows upward; its bottom edge stays.
6. A long press on a message lifts it and blurs the rest within about 1 s; a menu shows below.
7. A tap sent during a push or pop is dropped in the reference; Kessik should not drop it (a case taps during a transition and expects the target to respond).

Measurable properties: the shots in the folder are 326 by 720 px, about 0.8 px per point, so a measurement is good to about 1.5 pt. That is enough for ratios (bar height to screen width, side margin, the gap between box and tab bar, bubble max width as a share of the screen) and not for half-point alignment. Each ratio goes in the metric sheet as `reference` context only, never as an expected value.

What must be captured fresh (row 158, with the owner present, results stay in the private folder and only numbers and generic rules enter this repository):

- the collapse and expand of the tab bar on a scroll, at full speed, with its duration;
- a pull past the bottom and the top with the bar collapsed (does the bar change on the bounce);
- a small flick in a long chat (does the view jump);
- the keyboard rise and fall with the box. Mirroring cannot show this: it has no on-screen keyboard. The owner's own screen recording on the phone (Control Center), sent to the Mac, is the only way;
- the jump to bottom control: when it shows, where, and what a tap does;
- sheet detents and the drag to dismiss;
- the reply growth, the long press and the tab change, frame by frame, from the phone's screen recording;
- proportions at full resolution: `screencapture -l <window id>` of the mirroring window on a Retina display gives about twice the pixels of the saved shots.

### 1f. The real-device pass

Two parts, both after the simulator suite is green.

**Part 1: the same XCUITest suite on the phone.** `xcodebuild test-without-building -destination 'platform=iOS,id=<udid>'` runs the UI tests on the owner's iPhone with development signing, as `scripts/kessik phone` already installs builds. It gives real scroll physics, the real display rate, the real keyboard and real safe areas, and it can run the hitch metrics. It needs the phone connected to the Mac that runs xcodebuild (cable or the same network) and unlocked. It does not see haptics. It needs the owner's say-so (question 4).

**Part 2: Claude with computer use and iPhone Mirroring, on the MacBook.**

Can check:

- that each screen looks as the simulator's does on real hardware: safe areas, the Dynamic Island, real fonts, real glass;
- layout ratios and alignment to about 1 pt, from `screencapture` of the mirroring window;
- taps, typing with the Mac keyboard, and simple flows (send, open a sheet, change a tab);
- the app's state after a gesture, from a screenshot.

Cannot check:

- the on-screen keyboard (mirroring types with the Mac keyboard and shows none);
- motion: it sees screenshots, about one per second, so pops and jitter are invisible;
- real touch: wheel and drag scrolls were dropped or unreliable in the owner's session, a release can fail and turn a press into a drag, and taps during a push or pop are dropped. A scroll case run this way proves nothing either way;
- haptics, multi-touch, rotation, Face ID;
- anything when the phone is not near the MacBook.

So Part 2 is a short checklist (about 15 screens, one screenshot each, compared with the simulator screenshot of the same fixture), not the motion pass. For motion on the device, the owner records the phone's screen for two minutes while following a printed gesture list (row 159), sends the video to the Mac, and UIVerify analyzes it with the same edge probes as layer (b). The phone records at its own display rate, which is the truest view of a pop.

## 2. Catalogue of cases

Notation: `W` screen width; `S` = `BottomBarMetrics.side` (16); `H` = `BottomBarMetrics.height` (58); `g` = `Theme.Space.s` (8); `xs` = `Theme.Space.xs` (4). "Box" is the chat box's surface (not its padded container). Tolerance is 0.5 pt unless given. Layers: a (settled frames), b (trace and video), c (alignment and snapshot), d (prototype metric), e (reference rule). "R" marks a regression case for a known bug. Fixtures are in section 3.3.

Every case runs on Kessik Home, iPhone 17, iOS 26, dark, default text size, unless it says otherwise. The appearance, size and motion matrix is in section 2.10.

### 2.1 Chat

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| CH-1 | Open a long chat | longChat | The last message's bottom is above the box's top, and within 24 pt of it. The first frame shown is already at the bottom (no visible scroll on open) | a, b |
| CH-2 | Slow drag up 200 pt (toward older), release with no velocity | longChat | Offset changes by 200 plus or minus 10; zero `scrollTo`; bar minimizes once | a, b |
| CH-3 | R2: small flick toward older, 80 pt, fast | longChat at bottom | The view does not return to the last message: the first visible message after settle is older than before; zero `scrollTo` during and 1 s after | a, b |
| CH-4 | R2: small flick toward newer from the middle | longChat, scrolled to the middle | Travel within the scroll view's own deceleration (less than 1.5 screen heights); the view does not end at the last message unless less than that was left; zero `scrollTo` | a, b |
| CH-5 | R1: at the bottom, bar collapsed, pull 120 pt past the end, hold 0.5 s, release | longChat, minimized | After settle the bar is still minimized; the box's center stays on the round button's center; the trace has no minimizer change while the offset is past the end; the video shows no box move in the 1 s after the bounce | a, b, c |
| CH-6 | Same as CH-5 with a fast flick into the end (no hold) | longChat, minimized | As CH-5 | a, b |
| CH-7 | Pull past the top (pull to refresh) and release | longChat, scrolled to top | The refresh control shows; bars expanded (offset at or below 0 expands); after refresh the view stays at the top; zero `scrollTo` | a, b |
| CH-8 | Fling to the top in one long swipe | longChat with older pages | Older messages load when the top shows; the message at the top before the load stays within 2 pt of its place | a, b |
| CH-9 | New message arrives while reading older | lateReply, scrolled up 2 screens | Per rule CH-NEW (Opus, question 3). Recommended: the view does not move (first visible message within 2 pt), and a jump to bottom control shows | a, b, e |
| CH-10 | Tap the jump to bottom control (once it exists) | lateReply | One animated scroll to the end; the last message above the box | a, b |
| CH-11 | Send a message at the bottom | shortChat | The own bubble appears; the box empties in the same frame; exactly one `scrollTo`; the bubble's bottom above the box's top; the bar expanded | a, b, e |
| CH-12 | Send while scrolled up | longChat, scrolled up | One `scrollTo` to the end; the curve of the last message's edge moves one way | a, b |
| CH-13 | The thinking row shows and goes | thinking | Content above the thinking row does not move; when the reply replaces it, the content above moves by at most the height difference | b |
| CH-14 | Long press a bubble, then dismiss | longChat | The menu shows; after dismiss the offset is unchanged (within 1 pt) and the bars unchanged | a |
| CH-15 | Swipe from the left edge (drawer, item 85) half way, release | shortChat | The drawer springs back closed; the chat offset unchanged | a, b |
| CH-16 | Rotate to landscape and back | longChat, scrolled to the middle | The first visible message is still visible after each turn; the box's width is the screen's width less 2 S | a, c |
| CH-17 | Own bubble geometry | geometryChat | Trailing edge at `W - S`; width at most `W - 2S - 56`; text inset 12 horizontal and 8 vertical; radius 18 (from pixels, within 1 pt) | c, d |
| CH-18 | Assistant text geometry | geometryChat | Leading edge at `S`; width `W - 2S`; line spacing 2 | c, d |
| CH-19 | Rhythm | geometryChat | Gap between consecutive rows equals `Theme.Space.m` (12) | c |
| CH-20 | Equal one-line bubbles | geometryChat | All one-line own bubbles have the same height (within 1 px) and the same text baseline inset | c |
| CH-21 | Bubbles on the pixel grid | geometryChat | Bubble edges on whole pixels at scale 3 (warning) | c |
| CH-22 | Empty chat starter | emptyChat | Starter content does not overlap the box; centered on `W / 2` | a, c |
| CH-23 | Long code block scrolls sideways | longChat | A horizontal drag inside the block scrolls the block only; the chat's offset unchanged | a |
| CH-24 | Scroll while a reply grows (after row 86) | thinking then reply | No `scrollTo` while the user scrolls; the growth does not move content above it | b |
| CH-25 | Snapshot | longChat, shortChat, emptyChat | Matches baselines, light and dark | c |

### 2.2 Tab bar and chat box

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| BB-1 | Expanded geometry | shortChat | Box: `minX = S`, `maxX = W - S`, height `H`. Tab bar: `minX = S`, `maxX = W - S - (H + g)`, height `H`. Corner button: `H` by `H`, `maxX = W - S`, same center as the tab bar. Box bottom to tab bar top: `g` | a, c, d |
| BB-2 | Scroll down 30 pt past 40 pt | longChat, at top | Exactly one change to minimized; duration 0.15 to 0.45 s; the box moves down and right in one direction each | a, b |
| BB-3 | R3: minimized geometry | longChat, minimized | Round tab: `minX = S`, `H` by `H`. Box: `minX = S + H + g`, `maxX = W - S`. Box center Y equals the round tab's center Y within 0.5 pt (frames and pixels both) | a, c, d |
| BB-4 | R4: corner button when minimized | longChat, minimized | The Sessions corner button does not exist or is not hittable; nothing is drawn at the trailing side of the tab line | a, c |
| BB-5 | Scroll up 10 pt while minimized | longChat, minimized | One change to expanded; the corner button returns, growing from the trailing side (video: its left edge moves right to left only) | a, b |
| BB-6 | Tap the round tab | longChat, minimized | Expands; the selected tab unchanged; the chat offset unchanged within 1 pt | a, b |
| BB-7 | Expand does not scroll the chat | longChat, minimized | After BB-5 and BB-6, the chat offset changes by at most 1 pt (no jitter from an inset change) | a, b |
| BB-8 | Small back and forth scrolls | longChat | Alternate 10 pt down and 10 pt up eight times: at most one state change per 24 pt of travel (`TabBarMinimizer.settle`) | b |
| BB-9 | Bounce at the top while minimized | longChat, minimized, near top | Fling to the top: expands once at offset 0; does not minimize again on the bounce | a, b |
| BB-10 | Tab change | longChat | The new page slides 48 pt from the side of the old tab and fades in (video: page edge `x(t)` one way); the box and tab bar frames identical before and after | a, b |
| BB-11 | Tab change from minimized | longChat, minimized | Expand, then change tab: the new tab starts expanded | a |
| BB-12 | Each tab keeps its own minimize | longChat, longTasks | Minimize in Chat, change to Tasks, scroll Tasks down, change back: the rule the owner sets (today: any tab change expands) | a |
| BB-13 | Badge on the round tab | waitingJob, minimized | The badge's center is inside the top trailing quarter of the round tab; not clipped | c |
| BB-14 | Pushed page hides the bars | settingsPush | On push: no box, no tab bar, no top buttons. On back: bars at the BB-1 frames exactly | a |
| BB-15 | Select mode hides the bars | jobsSelect | Bars hidden in select mode, back at the BB-1 frames after | a |
| BB-16 | Bottom gap | shortChat | Tab bar bottom at the safe area bottom less `xs` (value confirmed by Opus in the metric sheet) | c, d |
| BB-17 | Tap during the minimize animation | longChat | A tap on the box while it moves focuses the box (not dropped, not sent to the tab bar under it) | a, e |
| BB-18 | Box never expands on a timer | longChat, minimized | Wait 10 s with no touch: still minimized | a, e |
| BB-19 | Snapshot of both states | shortChat, minimized | Matches baselines | c |

### 2.3 Tasks

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| TK-1 | Scroll a long list down and up | longTasks | Minimize and expand as BB-2 and BB-5; last row clears the bars at the end | a, b |
| TK-2 | Pull past the end, release | longTasks, minimized | As CH-5: stays minimized | a, b |
| TK-3 | Pull to refresh | longTasks | Bars expanded; list returns to 0; no jump | a, b |
| TK-4 | Tap the check circle | longTasks | The row shows done; rows below move up by the row's height in one direction; no row above moves | a, b |
| TK-5 | Leading swipe Done, half and release | longTasks | Half: springs back, nothing changes. Full: the row finishes | a, b |
| TK-6 | Segment switch | longTasks | The selected pill slides in one direction; list content changes; the offset resets to the top | a, b |
| TK-7 | Open and close the Done group | -KessikSampleDone | Rows above the group header do not move; rows below move one way | b |
| TK-8 | Add a task with the keyboard | longTasks | The field rides the keyboard (see KB); Return adds a row; the new row is visible | a |
| TK-9 | Row geometry | longTasks | Equal one-line row heights (at least 44); circle centered on the title's first line; separators start at the title's leading edge | c, d |
| TK-10 | Empty state | -KessikSampleTasksEmpty | Centered; clear of the bars | c |
| TK-11 | Tab badge count | waitingJob | The Tasks tab badge equals the number of jobs that wait | a |
| TK-12 | Snapshot | longTasks, empty | Matches baselines | c |

### 2.4 Jobs and Work

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| JB-1 | A waiting job card | waitingJob | Card at `S` margins; the action buttons equal in height; the amber state not tinted by the channel color | c |
| JB-2 | Enter and leave select mode | jobsSelect | Bars hide and return (BB-15); the list offset unchanged | a |
| JB-3 | Swipe to archive, half and full | jobsMany | Half springs back; full archives; rows below move up one way | a, b |
| JB-4 | Open a job's thread | waitingJob | See TC-1 | a, b |
| JB-5 | Long list scroll | jobsMany | As TK-1 and TK-2 | a, b |
| JB-6 | Row alignment | jobsMany | Titles share one leading edge; trailing chevrons share one trailing edge | c |

### 2.5 Sessions sheet

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| SS-1 | Open from the corner button | sessionsMany | The sheet rises in one direction; its top edge rests at the detent; the bars under it are unchanged | a, b |
| SS-2 | Drag down 30 percent and release slowly | sessionsMany | Returns to the detent | a, b |
| SS-3 | Drag down past the threshold | sessionsMany | Dismisses; afterwards the chat offset and the bars are unchanged | a, b |
| SS-4 | Scroll inside, then pull down at the top | sessionsMany | The list scrolls first; at the top the sheet follows the finger | a, b |
| SS-5 | Pull past the end inside the sheet | sessionsMany | Bounce; no change to the sheet's detent | b |
| SS-6 | Session row swipe | sessionsMany | One swipe behavior (system), with a full swipe; half springs back | a |
| SS-7 | Group header and row alignment | sessionsMany | Headers and titles share one leading edge; equal row heights per kind | c |
| SS-8 | Restore door (item 143) | sessionsMany | A job restore keeps its rules; the sheet reports the restore | a |
| SS-9 | Empty | sessionsEmpty | Centered; one clear action | c |
| SS-10 | Open while the keyboard is up | shortChat with focus | The keyboard goes down first, or the sheet sits above it; no overlap of sheet content and keyboard | a |
| SS-11 | Public edition: Sessions is a tab | public, sessionsMany | No corner button; the tab page clears the bars | a, c |

### 2.6 Settings

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| ST-1 | Open Settings | shortChat | Presents with the system transition; rows aligned on one leading edge | a, c |
| ST-2 | Push a page and swipe back half way, release | settingsPush | Returns to the pushed page; no bars shown on it | a |
| ST-3 | Swipe back fully | settingsPush | Back on the list; bars return at BB-1 frames when Settings is a tab page | a |
| ST-4 | Toggles | settings | Each toggle's knob ends at its side; the row does not change height | a |
| ST-5 | AX5 text | settings | Audit: no clipped text; rows grow; no overlap | a |
| ST-6 | Snapshot | settings | Matches baselines, light and dark | c |

### 2.7 Thread cover

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| TC-1 | Open from a task link | longChat with a link | iOS 18 and later: the first moving frame overlaps the link's frame (it grows from the link); full screen at rest | a, b |
| TC-2 | Close with the button | as TC-1 | Shrinks back into the link (last frame within 4 pt of the link's frame); the chat offset unchanged within 1 pt | a, b |
| TC-3 | Swipe down half way, release | as TC-1 | Returns to full screen | b |
| TC-4 | Swipe down fully | as TC-1 | Closes into the link | a, b |
| TC-5 | Reply in the thread | as TC-1 | The thread's box rides the keyboard (KB rules); the chat behind is unchanged | a |
| TC-6 | Snapshot | as TC-1 | Matches baselines | c |

### 2.8 Cards

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| CD-1 | Proposed card | -KessikSampleProposed | Card radius `Theme.Radius.card` (20); inner radii concentric (inner = outer less the inset); two buttons equal width and height | c, d |
| CD-2 | Hand-off card | handoffCard | Icon well, title and state share the rules of CD-1 | c |
| CD-3 | A card appears in the stream | lateCard | Content above it does not move; the card enters with one transition | b |
| CD-4 | Tap Approve | handoffCard | Progress, then a check or an inline error; the card height changes once | a, b |
| CD-5 | Chips under a reply | chipsChat | Equal chip heights; wrapping keeps the gap; the last chip clears the box | c |
| CD-6 | Snapshot | each card fixture | Matches baselines | c |

### 2.9 Keyboard

| ID | Case | Fixture | Expected | Layers |
|---|---|---|---|---|
| KB-1 | Focus the box | shortChat | The box rides the keyboard: box bottom at the keyboard top less `xs` (within 1 pt); tab bar and corner button gone; video: the box moves up in one direction and does not move again in the 1 s after | a, b |
| KB-2 | Focus the box while minimized | longChat, minimized | Expands first; then as KB-1 | a, b |
| KB-3 | Dismiss with a drag on the list (interactive) | longChat, focused | The box follows the keyboard; a release above half returns the keyboard | b |
| KB-4 | Dismiss fully | longChat, focused | Tab bar and corner button return at BB-1 frames; the chat offset keeps the last message above the box | a, b |
| KB-5 | Type a long draft | shortChat, focused | The box grows upward only: its bottom edge stays (within 1 pt) while its top moves up line by line; the last message stays above the box | a, b, e |
| KB-6 | Send with the keyboard up | shortChat, focused | The box empties and returns to one line; one `scrollTo` | a, b |
| KB-7 | Keyboard up, change tab with a hardware keyboard shortcut (if any) | shortChat | No orphaned box; the draft is kept in one field | a |
| KB-8 | Rotate with the keyboard up | shortChat, focused | The box rides the landscape keyboard; nothing clipped | a, c |

### 2.10 Matrix across all surfaces

These run on six key screens only (chat long, chat minimized, tasks, sessions sheet, settings, thread), to keep run time down.

| ID | Case | Expected | Layers |
|---|---|---|---|
| X-1 | Text sizes xSmall, Large, xxxLarge, AX3, AX5 | Audit passes; BB-1 and BB-3 relations hold (the round tab's glyph is capped at xxxLarge); the box grows in height only at AX sizes, and the minimized centerline rule still holds | a, c |
| X-2 | Light and dark | Snapshots match per appearance; fills match `Theme` in each | c |
| X-3 | Reduce Motion | The tab change has no slide (page `x` constant); minimize is a cross-fade or instant (the pop rule is off, the rest rule stays on); message appear without growth | b |
| X-4 | Increase Contrast | Audit contrast passes; strokes visible | a, c |
| X-5 | Landscape | Bars and box keep their relations; safe areas respected on both sides | a, c |
| X-6 | Public edition shell | Public tabs: no corner button; the bars keep BB-1 relations without it | a, c |
| X-7 | iOS 17 and 18 path (`PillTabBar` floating) | On an iOS 18 runtime: the floating bar's BB rules (question 5) | a, c |

## 3. Infrastructure

### 3.1 UI test targets in `project.yml`

- A new target template `KessikUITestBundle` with `type: bundle.ui-testing`, `platform: iOS`, `GENERATE_INFOPLIST_FILE: YES`, `SWIFT_VERSION: "5.0"`.
- `KessikUITests`: sources `UITests/Shared` and `UITests/Public`, `TEST_TARGET_NAME: Kessik`, depends on `Kessik`.
- `KessikHomeUITests`: sources `UITests/Shared` and `UITests/Home`, `TEST_TARGET_NAME: KessikHome`, depends on `KessikHome`.
- Two new schemes, `Kessik UI` and `Kessik Home UI`, that build the app and test only the UI bundle. The gate schemes `Kessik` and `Kessik Home` do not get the UI bundles: the gates stay as fast as today.
- `UITests/Shared` holds the helpers: `settle(_:)`, the gesture helpers, the relation asserts, the report writer, and `UITests/Expectations/metrics.json`.
- The xcodegen key names (`type: bundle.ui-testing`, `TEST_TARGET_NAME`) are from memory of the xcodegen spec and were not checked in this session; row 146 confirms them by running `xcodegen generate`.

### 3.2 The DEBUG-only test mode and the lock

One launch argument, `-KessikUITest`, read in one new file, `Kessik/Testing/UITestMode.swift`, whose whole body is inside `#if DEBUG`. In test mode:

- `KessikApp.init` builds `AppLock(isOn: { false })` in place of `AppLock.shared` (the initializer already takes `isOn`), so the cover never shows and `hasUnlocked` is true at launch;
- the splash is skipped and onboarding is marked done for this launch only, through a volatile `UserDefaults` domain, so the simulator's saved settings are not changed;
- the fixture named by `-KessikFixture <name>` is loaded, and `-KessikFakeAgent` is implied, so nothing connects to a Mac;
- the trace, the geometry probe and the state element (3.4) are on.

Guards, so it never reaches a release build:

1. Every reader is inside `#if DEBUG`; in a Release build the argument is ignored because no code reads it.
2. `scripts/check-public.sh --app` gets a list of test-only strings (`KessikUITest`, `KessikFixture`, `ui-trace`, `MotionTrace`) and fails when any is in the built app, as it does today for Kessik Home symbols. The self test plants one and proves the check fails.
3. A new `--test-strings-only` mode runs the same scan on a Release build of Kessik Home, which the personal words scan cannot read, and `scripts/archive.sh` runs it.

A finding to check first (row 146), not verified: launch arguments of the form `-key value` fill the `UserDefaults` argument domain, which wins over saved values for every read. `AppLock.isEnabled` reads `defaults.object(forKey: "requireFaceID")`, so `-requireFaceID NO` may turn the lock off in any build that can be launched with arguments, Release included. That would explain why a `defaults write` failed (the migration writes `true` once) while it also means the lock has an existing bypass. If it works, the lock should read the saved value only (`UserDefaults.standard.persistentDomain(forName:)`), and the test mode above stays the only bypass. On a phone, arguments can be passed only by a developer tool with a development build, so the risk is low, but the lock should not depend on that.

The existing `-KessikSampleMinimized` and `-KessikSampleSessions` reads in `SystemTabShell.swift` are not inside `#if DEBUG` (the other `-KessikSample` readers are). Row 147 moves them under it.

### 3.3 Fixtures

Named fixtures, all synthetic (no personal words, so `check-public.sh` stays clean). Home-only fixtures live in `Kessik/Features/Assistant/Testing/UITestFixtures.swift` so the public target does not compile them. Existing `-KessikSample` flags are reused where they fit.

| Fixture | Content |
|---|---|
| emptyChat | No messages; the starter |
| shortChat | Three messages |
| longChat | 120 messages: one-line, three-line and twenty-line, a code block wider than the screen, a list, a task link, a card, and older pages that load on reaching the top |
| geometryChat | Ten fixed messages for alignment: one-line own bubbles of different widths, a wrapping own bubble, one-line and long assistant text |
| thinking | A turn in progress (the typing row) |
| lateReply | Like longChat; the fake agent posts a reply 3 s after launch |
| lateCard | A card arrives 3 s after launch |
| chipsChat | A reply with four chips that wrap |
| longTasks | 60 tasks over three groups, with done items (`-KessikSampleTasks` and more) |
| waitingJob | One job that needs input, the badge on Tasks |
| jobsMany, jobsSelect | 30 jobs; the second opens in select mode |
| handoffCard | A hand-off card waiting for Approve |
| sessionsMany, sessionsEmpty | 12 sessions on two Macs, one that needs input; none |
| settings, settingsPush | Settings; Settings with a pushed page |

A launch with `-KessikSampleMinimized` starts minimized; a fixture can add `scrolledTo: <message index>` so a case starts in the middle without a gesture.

### 3.4 How tests read frames and state

Accessibility identifiers to add (only `sessions-corner` exists today). Names are stable and lower case with dots:

| Identifier | On | File |
|---|---|---|
| `bars.box` | the box's surface (not its padding) | `Kessik/Components/PillComposer.swift` |
| `bars.box.field`, `bars.box.send` | the field and the trailing button | `PillComposer.swift` |
| `bars.tabbar`, `bars.tab.<tab>` | the capsule and each tab | `Kessik/Components/PillTabBar.swift` |
| `bars.minimizedTab` | the round tab | `Kessik/App/SystemTabShell.swift` |
| `sessions-corner` | kept as is | `SystemTabShell.swift` |
| `top.drawer`, `top.status`, `top.avatar` | the top buttons | `Kessik/App/Shell.swift` |
| `chat.list`, `chat.row.<n>`, `chat.bubble.<n>`, `chat.text.<n>`, `chat.typing`, `chat.older`, `chat.jump` | the list, each row by index, the bubble shape, its text, the typing row, the loader, the jump control | `Kessik/Features/Assistant/ChatView.swift` |
| `tasks.list`, `tasks.row.<id>`, `tasks.check.<id>`, `tasks.segment` | | `Kessik/Features/Assistant/TasksView.swift`, `TaskLine.swift` |
| `jobs.list`, `jobs.row.<id>` | | `Kessik/Features/Assistant/JobsView.swift` |
| `card.<kind>.<id>`, `card.<kind>.<id>.primary`, `.secondary` | cards and their buttons | `HandoffCardView.swift` and the chat card views |
| `sessions.sheet`, `sessions.row.<id>`, `sessions.group.<name>` | | `Kessik/Features/Sessions/SessionsSheet.swift` |
| `thread.root`, `thread.close` | | `Kessik/Features/Assistant/TaskThreadView.swift` |
| `settings.root`, `settings.row.<key>` | | `Kessik/Features/Settings/SettingsView.swift` |

A container that gets an identifier keeps its children reachable with `.accessibilityElement(children: .contain)`. Identifiers do not change VoiceOver labels.

The state element: in test mode the shell adds one hidden 1 by 1 pt element, `debug.state`, whose `accessibilityValue` is a short JSON string: `minimized`, `keyboardUp`, `selection`, `offset`, `phase`, `scrollToCount`, `sheet`. A test reads `app.otherElements["debug.state"].value` after each settle. This is how a case asserts "still minimized" and "zero `scrollTo`" without the trace file.

### 3.5 The runner and its output

`scripts/ui-verify.sh [--edition home|public] [--suite smoke|full|motion|matrix] [--case ID] [--update-baselines]`:

1. `xcodegen generate`.
2. `xcodebuild build-for-testing -scheme 'Kessik Home UI' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`. Every `xcodebuild` goes through `wk` as it does today. "waiting for a xcode place" means wait; the script never kills it.
3. Status bar override, appearance, content size.
4. For the motion suite: start `xcrun simctl io booted recordVideo --codec h264 <run>/motion.mov`, log the start time.
5. `xcodebuild test-without-building ... -only-testing:<suite> -parallel-testing-enabled NO -resultBundlePath <run>/result.xcresult`.
6. Stop the recording; `xcrun xcresulttool export attachments --path <run>/result.xcresult --output-path <run>/attachments`; copy traces from `simctl get_app_container booted <bundle id> data`.
7. `swift run --package-path Tools/UIVerify uiverify analyze <run>`: frame relations, trace rules, video probes, snapshot and frame-baseline diffs.
8. Write `<run>/report.jsonl` and `<run>/report.md`.

`<run>` is `build/ui-verify/<yyyy-mm-dd-hhmm>/`, git-ignored.

`report.jsonl`, one line per check:

```
{"case":"BB-3","surface":"bars","title":"Minimized: box on the round tab's centerline","layer":"c","verdict":"fail","expected":"box.midY == minimizedTab.midY","measured":"box.midY 812.0, minimizedTab.midY 816.0","delta":4.0,"tolerance":0.5,"screenshot":"attachments/BB-3-rest.png","clip":"clips/BB-3.mov","trace":"traces/BB-3.jsonl","note":""}
```

Verdicts: `pass`, `fail`, `flaky` (failed, then passed on the one retry), `needs-review` (a pixel or frame baseline changed), `skipped` (with a reason).

`report.md`: counts first; then a table of failures (case, expected, measured, screenshot path); then flaky cases; then needs-review items with their diff image paths; then the run time. It is written so that a Haiku summary is a copy of the failure table plus one line per needs-review item.

Baselines: frame baselines (JSON, small) are committed under `UITests/Baselines/frames/`. Pixel baselines are not committed to this public repository (size, and they would change with every Theme change); they live on the mini under `~/Library/Application Support/KessikUIBaselines/<edition>/<case>-<appearance>-<size>.png`, and a manifest of their hashes is committed (question 1). `--update-baselines` writes new ones only for cases a reviewer approved by ID.

### 3.6 The xcode slot, memory and run time

- One simulator, iPhone 17, the same device the gates use. The runner boots it if needed and never boots a second one. It does not shut down a simulator that it did not boot.
- The UI suite runs as one `wk` job (build, then test). It never runs beside a gate.
- Memory: one simulator plus the test runner fits in the 7 GB free on the mini; the video at h264 is about 20 to 40 MB per minute (estimate) and goes to disk, not memory. UIVerify reads the video one frame at a time.
- Run time (estimates, to be measured in row 146): build for testing 5 to 8 min when cold; about 10 to 15 s per case (launch 3 to 5 s, gesture and settle 2 to 6 s, screenshot and audit 1 to 2 s).
  - smoke: 25 cases (the four regressions, BB-1 to BB-7, CH-1 to CH-7, KB-1, KB-4, SS-1, TC-1, TC-2): about 6 min plus the build;
  - full: about 130 cases: 25 to 35 min;
  - matrix: six screens by five sizes by two appearances plus Reduce Motion: about 15 min;
  - motion (video on): the 30 cases with layer b: about 10 min, plus 2 to 4 min of analysis.
- When: smoke after any row that touches `Kessik/App`, `Kessik/Components` or a chat or sheet view; full and matrix nightly on the mini; device pass monthly and before a release.

## 4. Model roles

| Work | Who | Why |
|---|---|---|
| The rules: the metric sheet (`ui-metrics.md`, `metrics.json`), motion rules (durations, direction, rest), the intended deviations from the prototype, rule CH-NEW, and which elements must be on the pixel grid | Opus | Needs judgment about design intent and the owner's decisions, and reads the prototype and the reference notes |
| Test cases, identifiers, fixtures, the runner, UIVerify, and the fixes for bugs the suite finds | Sonnet | Well-specified build work from the rules |
| Running the suite and writing the summary | Haiku | Mechanical: run one script, copy the failure table, list needs-review items, open a board row draft per new failure with the case ID and paths |
| Reviewing changed baselines and prototype contact sheets | Opus first, then the owner on the phone for anything that changes how a screen looks or moves | A pixel diff says what changed, not whether it is better |
| Feel: haptics, timing that "feels right", the device recording | The owner | No machine sees haptics; the owner is the judge of feel |

What Haiku cannot judge, and must not be asked to:

- whether a pixel or frame diff is a regression or an improvement;
- whether a difference from the prototype is a bug or a deliberate choice (the metric sheet says; when it says `open`, Haiku reports it and stops);
- whether a flaky case is a race in the app or in the test;
- whether motion looks right beyond the numeric rules;
- whether a case's expected value is wrong after a design change.

Haiku never runs `--update-baselines`, never edits a case, and never marks a failure as expected.

## 5. Board rows to add

Numbered from 146 (145 is this scope). Not written to `PASSOFF.md`; the board runner adds them. Every row's gates include the repository gates: `xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); the same with `-scheme 'Kessik Home'` (exit 0); `scripts/check-public.sh`.

**146. UI test targets, test mode and a spike.** Sonnet. Scope-first: no (this document is the scope). Files it owns: `project.yml`, `UITests/Shared/` (new), `UITests/Home/SpikeTests.swift` (new), `UITests/Public/SmokeTests.swift` (new), `Kessik/Testing/UITestMode.swift` (new), `Kessik/App/KessikApp.swift`, `scripts/check-public.sh`, `scripts/archive.sh`. Waits on: nothing. Done when: `xcodegen generate` succeeds; `xcodebuild test -scheme 'Kessik Home UI' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation -only-testing:KessikHomeUITests/SpikeTests` exits 0 and the spike reports in its test log: (1) whether `XCUIElement.frame` of the box follows the `visualEffect` offset when minimized, (2) the cost of one frame read in ms, (3) the frame rate of a 10 s `simctl io booted recordVideo` during a scroll, (4) the time per case, (5) whether `-requireFaceID NO` passes the lock in a Debug build without test mode; `scripts/check-public.sh --self-test` exits 0 with the new test-strings plant; the gates are green.

**147. Fixtures and the state element.** Sonnet. Scope-first: no. Files: `Kessik/Features/Assistant/Testing/UITestFixtures.swift` (new), `Kessik/Testing/DebugStateElement.swift` (new), `Kessik/App/SystemTabShell.swift` (state element, the `#if DEBUG` move of the sample reads), `Kessik/Features/Agent/AgentClient.swift` (fixture hook in the fake agent). Waits on: 146. Done when: a UI test launches each fixture in 3.3 and reads `debug.state`; the gates are green.

**148. Accessibility identifiers.** Sonnet. Scope-first: no. Files: the files in the 3.4 table. Waits on: 146. Done when: `UITests/Home/IdentifierTests.swift` finds every identifier in 3.4 on its fixture; `xcodebuild test -scheme 'Kessik Home UI' ... -only-testing:KessikHomeUITests/IdentifierTests` exits 0; VoiceOver labels unchanged (unit tests that read labels still pass); the gates are green.

**149. Motion trace and geometry probe.** Sonnet. Scope-first: no. Files: `Kessik/Testing/MotionTrace.swift` (new), `Kessik/Testing/UIProbe.swift` (new), `SystemTabShell.swift` and `ChatView.swift` (trace calls only). Waits on: 147. Done when: a UI test scrolls longChat and the trace file holds one line per frame with the fields in 1b, and a `scrollTo` event with its caller tag; a unit test in `KessikHomeTests` replays a recorded pull-past-the-end trace into `TabBarMinimizer` and expects no change; the gates are green.

**150. UIVerify tool.** Sonnet. Scope-first: no. Files: `Tools/UIVerify/` (new Swift package). Waits on: 146. Done when: `swift test --package-path Tools/UIVerify` exits 0 with tests for frame extraction from a short sample movie made by the test itself, edge tracking on synthetic frames (a pop, a reversal, a second move after rest, and a clean move), the snapshot diff with masks, and the radius fit.

**151. The runner and the report.** Sonnet. Scope-first: no. Files: `scripts/ui-verify.sh` (new), `.gitignore` (the `build/ui-verify/` line). Waits on: 147, 149, 150. Done when: `scripts/ui-verify.sh --suite smoke` on the mini writes `build/ui-verify/<run>/report.jsonl` and `report.md` in the 3.5 format with at least one pass and one deliberate fail from a test-only failing case, then that case is removed; the run used one simulator and waited for `wk`.

**152. The metric sheet and motion rules.** Opus. Scope-first: no (it is a rules document). Files: `docs/design/ui-metrics.md` (new), `UITests/Expectations/metrics.json` (new). Waits on: nothing (can start now). Done when: every metric in the 1d table has a status (`match`, `deliberate` with its source, or `open` with a question for the owner); rule CH-NEW is written; the motion rules have numbers; `python3 -c "import json;json.load(open('UITests/Expectations/metrics.json'))"` exits 0.

**153. Build out the prototype for comparison.** Opus. Scope-first: no. Files: the owner's Design artifact "Kessik prototype" (outside this repository), `docs/design/ui-metrics.md` (the prototype column). Waits on: owner's answer to question 2. Done when: the ten items in 1d are in the artifact; headless Chrome renders each listed state from a URL query to a 1206 by 2622 PNG with the `store-shots.sh` call at width 402.

**154. Cases: chat, bars and keyboard.** Sonnet. Scope-first: no. Files: `UITests/Home/ChatTests.swift`, `BarsTests.swift`, `KeyboardTests.swift` (new). Waits on: 148, 149, 151, 152. Done when: CH-1 to CH-25, BB-1 to BB-19 and KB-1 to KB-8 exist; the four regression cases (CH-3, CH-5, BB-3, BB-4) fail on a branch with each fix reverted and pass on `main` (the row says the commits it reverted to prove this); `scripts/ui-verify.sh --suite full --case 'CH-*,BB-*,KB-*'` exits 0 on `main`.

**155. Cases: tasks, jobs, cards, thread.** Sonnet. Scope-first: no. Files: `UITests/Home/TasksTests.swift`, `JobsTests.swift`, `CardsTests.swift`, `ThreadTests.swift` (new). Waits on: 154. Done when: TK, JB, CD and TC cases exist and `scripts/ui-verify.sh --suite full --case 'TK-*,JB-*,CD-*,TC-*'` reports no unexplained failure; each real failure has a board row draft in the report.

**156. Cases: sessions, settings, public edition and the matrix.** Sonnet. Scope-first: no. Files: `UITests/Home/SessionsTests.swift`, `SettingsTests.swift`, `MatrixTests.swift`, `UITests/Public/PublicShellTests.swift` (new). Waits on: 154. Done when: SS, ST and X-1 to X-6 cases exist and `scripts/ui-verify.sh --suite matrix` and `--edition public --suite full` complete with a report.

**157. Baselines and review flow.** Sonnet builds, Opus reviews. Scope-first: no. Files: `UITests/Baselines/frames/` (new), `UITests/Baselines/manifest.json` (new), `scripts/ui-verify.sh` (the `--update-baselines` path). Waits on: 151, owner's answer to question 1. Done when: a first full run records baselines; a second run with no change reports zero needs-review; a run after a one-point change to a test-only padding reports exactly the moved elements and a diff image, then the change is reverted.

**158. Fresh reference capture.** Opus with computer use on the MacBook, owner present. Scope-first: no. Files: the owner's private observation folder (outside this repository), `docs/design/ui-metrics.md` (generic rules and numbers only). Waits on: 152. Done when: each item in the 1e "captured fresh" list has a measured number or a generic rule in the metric sheet with status `reference`; `grep -i` of the metric sheet for every proper noun in the private notes finds nothing.

**159. Device pass.** Sonnet writes the gesture list and the device run; the owner records. Scope-first: no. Files: `docs/design/device-pass.md` (new, the printed gesture list and the screenshot checklist), `scripts/ui-verify.sh` (`--device <udid>` and `--analyze-recording <file>`). Waits on: 154, owner's answer to question 4. Done when: `scripts/ui-verify.sh --device <udid> --suite smoke` runs the smoke suite on the phone, and `--analyze-recording` reports the motion rules for one owner recording of the gesture list.

**160. Nightly run and summary.** Haiku. Scope-first: no. Files: none in the repository (a scheduled job on the mini that runs `scripts/ui-verify.sh --suite full` and `--suite matrix` after the board is idle). Waits on: 155, 156, 157. Done when: three nightly reports exist, each with a Haiku summary of at most 20 lines naming failed case IDs, expected and measured values, and screenshot paths, and no baseline was updated by the job.

## 6. Open questions for the owner

1. **Where do pixel baselines live?** Recommendation: frame baselines (small JSON) in the repository; pixel baselines on the mini outside the repository, with a hash manifest committed. This repository is public and the images would change with each Theme change.
2. **Build out the prototype as in 1d (URL states, a 402 pt frame, long chat, keyboard, light mode, the Sessions button, thread, Settings, empty states, motion numbers)?** Recommendation: yes, by Opus in row 153, with the owner approving the changed board, because without it the comparison covers only the resting chat and the bars.
3. **A new message while reading older messages: stay in place or jump to the end?** The app jumps today (`onChange(of: messages.last?.id)` calls `scrollDown`). Recommendation: stay in place and show a round jump to bottom control above the box at the trailing side, as the reference does; jump only when the view was already at the end.
4. **May the suite run on your phone, and will you make one two-minute screen recording per month?** Recommendation: yes to both. The phone run gives real scroll physics and the keyboard; the recording is the only way to see real motion frame by frame, and the only way to see the reference's keyboard behavior.
5. **Install one iOS 18 simulator runtime for the iOS 17 and 18 shell path?** Recommendation: yes, one runtime, used only by a monthly bars run (X-7), with the iOS 26 simulator shut down first so only one runs. The floating `PillTabBar` path has no other check today.

## Not verified

- Whether `XCUIElement.frame` follows a `visualEffect` offset, and the cost of one frame read (row 146).
- The simulator video's frame rate and frame drops under load (row 146).
- Whether `-requireFaceID NO` passes the lock through the argument domain (row 146).
- The xcodegen keys for a UI test target (row 146).
- Whether `-UIPreferredContentSizeCategoryName` still sets the text size on iOS 26; `simctl ui content_size` is the fallback.
- iPhone 17 safe area values and all run times in 3.6 (row 146 measures).
- How `wk` lets one script hold one xcode place for a build and a test in a row (row 151 reads `wk`'s help).
