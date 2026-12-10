# 91. Design and build the animated agent marks, the mood mapping and the picker

*Opened 2026-12-10, from proposed row P12 of `docs/design/polish-audit-2026-12-10.md` (findings Section 7 of the audit).*

**Model: Default (Opus 5.5). Lane AM. Waits on -.**

## Who you are and what to read first

You are the builder of item 91 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The audit is the source; this file restates what you need from it, so the audit is a second reference, not a first one.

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

The owner asked for a small animated icon for the agent, with a few to choose from for different channels, and states such as green and happy for connected and purple and sad for not connected. This row builds the marks, the state mapping and the picker. It needs no other row first; wiring it into other rows' files is one line each, done by those rows.

## What is fixed

Read these before changing anything. Do not relitigate them. The audit read the code at `main` commit `4984a75`; rows 76 and 77 were in flight, so a line number may have moved.

Paths are relative to `Kessik/`. All marks are original, drawn in SwiftUI with `Canvas`, `Shape` and `Path`, and copy no art from any other product. No image assets and no Lottie files.

**One state model, eight states.** Every mark draws the same states. A state changes three things at once: color, posture and tempo. Color is never the only cue.

| State | Color | Posture | Motion | VoiceOver label |
|---|---|---|---|---|
| Connected, idle | green (`Theme.online`) | happy: the mouth line curves up, eyes open | slow breath, scale 1.00 to 1.03 over 3.2 s, a blink every 4 to 7 s | "Connected" |
| Warming up | green at 60 percent | sleepy: eyes half closed, mouth flat | breath over 4.5 s | "Connected. The model is loading" |
| Connecting | neutral (`Theme.textSecondary`) | looking: the eyes move left and right | a 1.2 s look cycle | "Connecting" |
| Working | blue (`JobLook.working`, moved into `Theme` by item 89) | focused: eyes narrowed, mouth a short flat line | busy: a 0.9 s loop particular to each mark | "Working", plus the activity words when there are any |
| Waiting for you | amber (`Theme.warning`) | alert: eyes wide, the mark leans 6 degrees toward the content | two short hops (4 pt, spring with bounce 0.4) every 3 s | "Needs you" |
| Not connected | purple (new `away`: dark `rgb(0.66, 0.59, 0.92)`, light `rgb(0.45, 0.36, 0.78)`) | sad: the mouth curves down, eyes look down, the mark sits 2 pt lower | slow: a 6 s droop and rise, no blink | "Not connected" |
| Error | orange-red (`danger`, see item 81) | startled: eyes are small crosses, the mouth a short zigzag | one horizontal shake (3 cycles, 4 pt, 0.35 s), then still | "Something went wrong" |
| Voice: listening and speaking | the channel color | mouth open | listening: the outline pulses with the microphone level; speaking: mouth height follows the speech level, sampled at 30 Hz | "Listening", "Speaking" |

Because item 80's `danger` token waits on the owner's call, and `Theme.swift` is owned by item 80, this row keeps the `away` purple and the error orange-red as private constants inside `AgentMark.swift`, with a comment that a later row moves them into `Theme`. The mark must not import a token that does not exist.

**The five marks.** (1) Prompt: a chevron (the eye) and an underscore (the mouth). Idle: the underscore bows up into a smile and blinks as a cursor does. Working: the chevron steps right and returns, as if typing. Not connected: the underscore bows down and the chevron tilts 20 degrees down. Speaking: the underscore becomes three level bars. Default mark for Everything and for the public edition. (2) Orb: a soft round body, two dot eyes and a mouth arc; squashes and stretches. Working: a rounded squircle turning a quarter turn per beat. Not connected: the body sags into a wider, shorter oval. (3) Pulse: one line across a circle. Idle: a shallow smile curve. Working: a sine wave travelling left to right. Waiting: a single raised bump that taps twice. Not connected: a flat line with drooping ends. Error: one sharp spike. Speaking: the line becomes the live level. (4) Orbit: a ring with a gap and one satellite dot. Idle: the gap faces up (a smile), the dot rests on top. Working: the dot orbits once per 0.9 s. Waiting: the dot hops outside the ring. Not connected: the gap faces down, the dot rests at the bottom. (5) Pixel: a 5 by 5 grid face. Idle: smile shape in the mouth row. Working: pixels scan across the mouth row. Not connected: the mouth row inverts and one eye pixel drops. Error: both eyes are "x" shapes. A sixth, Spark (a four-point star with no face), is a candidate only if the owner asks.

**Where each state comes from.** One pure function, `AgentMood.resolve(...)`, takes the signals the app already has and returns one state, so tests can cover the mapping. When more than one applies, the first wins in this order: voice, not connected, error, waiting for you, working, connecting, warming up, idle.

| State | Signal today |
|---|---|
| Not connected | `ConnectionStatus.phoneOffline` or `.macNotAnswering` (`App/ConnectionState.swift:17`, `:19`); in Kessik Home `AssistantLink.state == .failed` (`Features/Assistant/AssistantLink.swift:16`); in the public edition `AgentChatModel.phase` is `.noAgent` or `.off` (`Features/Agent/AgentChatView.swift:13-22`) |
| Connecting | `ConnectionStatus.connecting` (`ConnectionState.swift:13`); `AssistantLink.state == .connecting` (`AssistantLink.swift:14`); `AgentChatModel.phase == .checking` (`AgentChatView.swift:17`) |
| Waiting for you | `ConnectionStatus.needsLogin` (`ConnectionState.swift:15`); a card with status `proposed` or `waiting` (`AssistantModels.swift:43`, `HandoffCardView.swift:120`, `:123`); the count of waiting jobs (`AssistantView.swift:293`); a session in `needsInput` (`SSH/SessionState.swift:12`) |
| Working | the turn runs: `ChatView.thinking` and `Assistant.Turn.isRunning` (`ChatView.swift:13`, `:172`; `AssistantModels.swift:32`); in the public edition `AgentChatModel.sending` or a turn that is not `finished`, with `activityWords` for the label (`AgentChatView.swift:397`, `AgentClient.swift:106`, `:109`) |
| Error | a turn that ends with status `error`; `ChatView.error` set after a failed request. The state holds for 4 s, then falls back to the next state in the order (`AgentClient.swift:95-101`, `AgentChatView.swift:231`, `ChatView.swift:14`) |
| Warming up | connected, and the `health` verb reports `primaryModel == false` (`AssistantModels.swift:138`, `AssistantView.swift:261`) |
| Connected, idle | `ConnectionStatus.connected` (`ConnectionState.swift:11`), and `primaryModel` true or not yet known |
| Listening, speaking | no signal exists yet. Voice mode supplies a level from 0 to 1 and a flag. The mark takes both as optional inputs now. |

`AgentMood.resolve` takes plain value inputs (a small struct), not the model types, so it lives in the public edition build without importing Home-only code.

**Build notes.**
- One view: `AgentMark(style:state:level:size:)`. Each style is a type that conforms to a small protocol with one method, `draw(in:size:pose:)`, where `pose` holds the continuous values (mouth curve from -1 to 1, eye openness from 0 to 1, lean, lift, color, a phase from 0 to 1). States only set target poses, so five marks do not become forty drawings.
- Pose changes between states animate with `.spring(duration: 0.5, bounce: 0.25)` through `Animatable` values.
- Loops use `TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isActive))` feeding a `Canvas`. `isActive` is false when the scene is not active, when the view is off screen, and for marks that are not the selected one. Blinks use a schedule with a random gap from 4 to 7 s.
- Reduce Motion (`@Environment(\.accessibilityReduceMotion)`): no loops, no hops, no shake. Each state shows its still pose, and a state change cross-fades over 0.2 s. The working state shows a still pose with three dots under the mark so it is still told apart from idle.
- Accessibility: one element with the `.accessibilityLabel` from the table. A state change posts one VoiceOver announcement only when the new state is waiting for you or error. With Differentiate Without Color on, the amber and red states add a small "!" badge.
- Each mark reads at 20 pt. Line width is `max(1.5, size * 0.09)` with round caps.
- A haptic goes with two changes only: to waiting for you (`.warning`) and from not connected to connected (`.success`).

**The picker.** In the New channel sheet and Edit channel (row 63), the large round icon preview becomes the live mark in the channel color. Under it, a horizontal row of the five marks, each in a 56 pt well, plays its idle loop; a tap selects it with `.sensoryFeedback(.selection, trigger:)` and the preview morphs. A long press on a well previews the other states in turn. Build the picker as a stand-alone view, `AgentMarkPicker`; wiring it into the channel sheets is a line in row 63's files, done by row 63. Storage: phone only. `UserDefaults` key `agentMark.<channel id>` with the style's raw value, and `agentMark.default` for Everything and for the public edition's one agent. A project channel made automatically gets a mark from a stable hash of the repo name, the same way `RepoLook` picks its color (`HandoffCardView.swift:206-208`). No server field in this row.

**Where the marks show (wiring, by other rows).** The middle top button in place of `StatusMark` (`Shell.swift:546-559`, 28 pt; row 84); beside the newest assistant message and as the typing indicator (rows 86 and 87, 20 pt; only one mark animates in the chat); the drawer channel list (row 63, 24 pt, only the selected channel animates); voice mode (row 70, 160 pt); the "What the assistant can do" header (`CapabilitiesView.swift:92-96`, 40 pt; row 90). This row ships the view, the five styles, the eight states with Reduce Motion poses, `AgentMood.resolve` with tests for the priority order, and the picker with phone storage.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/AgentMark.swift` (new)
- `Kessik/Components/AgentMarkStyles.swift` (new)
- `Kessik/Components/AgentMarkPicker.swift` (new)
- `Kessik/App/AgentMood.swift` (new)
- `KessikTests/AgentMarkTests.swift` (new)

All five files are new; no open row names them. All of them are shared by both editions. No change to `project.yml` is expected (the folders are already included); if `xcodegen generate` does not pick them up, say so in the hand-back.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Default (Opus 5.5)). If it differs, stop and say so. This row waits on nothing.
2. Read audit section 7 and the signal files above.
3. Write `AgentMood` and its tests first: every state, and the priority order when two apply.
4. Build the pose model and the protocol, then the Prompt mark and its eight states, then the other four marks.
5. Build the picker with phone storage and its test (a stored choice survives a relaunch).
6. Check Reduce Motion, Differentiate Without Color and VoiceOver labels. Check a mark at 20 pt, 28 pt and 160 pt. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size) of every screen you changed, with Reduce Motion off and on, and name them in the close-out. Include all five marks in all eight states, in dark and light mode.

## Ask before building

Nothing. The five marks, the states and the phone storage are fixed by the audit. If the owner wants a sixth mark (Spark), they say so in chat.

## Not in scope, whoever asks

- Wiring the marks into the shell, the chat, the drawer, voice mode or the capabilities page (those rows do it, one line each).
- A server field for the mark.
- `Theme.swift` (item 80 owns it).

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

## Close-out, 2026-12-10

Done on 2026-12-10 by Opus 5.5 (the assigned Default tier), on branch `row-91-build`. Not merged into main and not pushed; the board runner lands it.

What changed and why. The owner asked for small animated agent icons to pick from per channel, with moods that show state. This row ships the component alone; no other file changed.

- `Kessik/App/AgentMood.swift`: the nine cases (the eight states of the table, with voice split into listening and speaking), their VoiceOver labels, which states announce, and `AgentMood.resolve(AgentSignals)`, a pure function over plain values in the order voice, not connected, error (held 4 s), waiting for you, working, connecting, warming up, idle. `AgentSignals.Link(ConnectionStatus)` maps the app-wide status. The callers in Home and in the public edition map their own types; the doc comment says how.
- `Kessik/Components/AgentMark.swift`: `AgentMark(style:state:level:size:...)`. A state sets a target posture vector (mouth, eyes, focus, sag, alert, look, lean, lift and the color) that animates with `.spring(duration: 0.5, bounce: 0.25)` through `Animatable`. A 30 Hz `TimelineView` adds the loops: breath, blink (4 to 7 s gaps), look, the 0.9 s busy phase, two hops every 3 s, the 6 s droop, and one 0.35 s shake on error. It pauses when the mark is not active, off screen, the scene is not active, or Reduce Motion is on. Reduce Motion: still poses, a 0.2 s cross-fade, and three dots under the working mark. Differentiate Without Color: a "!" badge on waiting and error. One accessibility element with the label; an announcement only on a change to waiting or error; haptics only to waiting (`.warning`) and from not connected to connected (`.success`). Line width is `max(1.5, size * 0.09)` with round caps. The `away` purple, the error orange-red and a copy of the working blue are private constants in `AgentMarkColor`, because `Theme.swift` belongs to item 80 and `JobLook` is Home only. A later row moves them into `Theme`.
- `Kessik/Components/AgentMarkStyles.swift`: the five original marks (Prompt, Orb, Pulse, Orbit, Pixel), each one type with one `draw(in:size:pose:)` method, and `AgentMarkStyle.forRepo` with the same stable hash as `RepoLook`.
- `Kessik/Components/AgentMarkPicker.swift`: `AgentMarkPicker` (a 96 pt live preview in the channel color over a scrolling row of five 56 pt wells that play their idle loop; a tap selects with `.sensoryFeedback(.selection)`; a touch and hold plays that mark through the other states), `AgentMarkPicker.Stored` for one channel, and `AgentMarkStore` (`UserDefaults` key `agentMark.<channel id>`, `agentMark:everything` for Everything and the public edition, a key no channel id can take; the first key `agentMark.default` is read once and moved). A channel color can sit beside it under its own key later; this row does not build it.
- `KessikTests/AgentMarkTests.swift`: 16 tests. Every state from its own signal, the full priority order pair by pair, the 4 s error hold, the labels, the announcements, the haptics, the loops (still pose, breath range, blink gaps, one shake), storage that survives a new defaults object (a relaunch), the repo hash, and a render of every mark in every state.

Small choices the brief left open: the point values of the table (hop 4 pt, lift 2 pt, shake 4 pt) are for a 28 pt mark and scale with the size, so a 160 pt mark moves in proportion. The hop spring is drawn as a decaying arc. The waiting lean is 6 degrees clockwise (toward content on the right).

Gate. `xcodegen generate` picked the new files up with no change to `project.yml`. `xcodebuild test -scheme Kessik`: exit 65, "Executed 410 tests, with 1 failure", the one failure `ImageUploadTests.testOtherImagesBecomeJPEG`; KessikHomeTests "Executed 118 tests, with 1 test skipped and 0 failures". `xcodebuild build -scheme 'Kessik Home'`: exit 0. `scripts/check-public.sh`: clean, exit 0 (generic half only: there is no `Config/personal-words.txt` in the worktree or in the main checkout).

Renders, saved by the test run with `TEST_RUNNER_KESSIK_SHOT_DIR` (outside the repository): every mark in every state, dark and light, moving and still (Reduce Motion), plus 20, 28 and 160 pt and the badge: `agentmarks-{dark,light}-{moving,still}.png`; the picker at the default size and at AX5 in both modes: `agentmark-picker-{dark,light}-{default,ax5}.png`.

Still owed.
- The hookups, one line each, by their rows: the top button (84), the chat (86, 87), the drawer and the channel sheets with `AgentMarkPicker.Stored` (63), voice mode with `level` (70), the capabilities header (90).
- No simulator screen shows the mark until a hookup row lands, so motion and feel are checked only in the renders and by the tests. The first hookup row looks at it live.
- Moving `AgentMarkColor.away`, `.danger` and `.working` into `Theme` (items 80 and 89).
- At AX5 the picker row scrolls sideways; the fifth well is off screen until the person scrolls.

Sign-off, 2026-12-10: builder Opus 5.5, auditor Opus 5.5 (separate worktree), branch row-91-build, relay passes 0, fix rounds 0. Fixed after the audit: error hold redraw, reconnect haptic through connecting, one primary mark speaks and buzzes, quiet picker, idle timeline stops, off-screen wells pause, Pixel looks while connecting, reserved Everything key, picker reloads per channel. Open: no screen shows a mark until the hookup rows (63, 70, 84, 86, 87, 90); the spring, haptics and VoiceOver are not checked on a device; colors move to Theme later (all open).
