# Reference observation: what makes the reference assistant feel polished, and where Kessik takes it (2026-12-10)

Scope only. This document builds nothing. It turns the owner's observation notes of a reference assistant app into Kessik design input and board rows. The reference is the proactive assistant app that `docs/design/duet-gap-2026-12-10.md` calls "Duet", and this document uses the same name.

The source is the owner's private notes, written on 2026-12-10 while the owner used the reference app on their own phone through iPhone Mirroring, plus the owner's answers to what mirroring could not show (haptics, the reply animation, gestures). The notes, the raw log and the screenshots stay outside this repository. This document describes behavior only: it copies no art, names, icons, exact visuals or private content, and Kessik draws everything with its own `Theme`.

Every SwiftUI and UIKit API named here was checked against the interface files of the installed iOS 27.2 simulator SDK. Context7 was not available in the session that wrote this document, so no live documentation was read. The app deploys to iOS 17, so each API carries its minimum version where that is above 17.

Rows named here are Kessik board rows (`PASSOFF.md`). Home-server items are named by their number on the home-server board, or as "home-server item TBD" where the board runner has not numbered them yet.

## 1. A decision from the owner, 2026-12-10: Kessik Home is chat-first

The owner decided on 2026-12-10 that Kessik Home is a clean chat with the home agent. The home agent has the agency: it runs tasks, uses the browser, coordinates other agents and makes tasks, and the phone shows a clean chat of what it does and what it reports (what it is doing, its steps, its questions, its results).

The owner revised the decision the same day (2026-12-10). The first version took sessions and terminals out of Kessik Home altogether. The revision keeps them in Home as a second-class place: the owner reaches them through the agent chat, from inside a job or task (a quiet "Open the terminal" link in the job's detail, under the agent's steps), and one level down for all sessions (a "Sessions" place in the drawer). The main surface stays the clean chat with the home agent. The public edition keeps Sessions as a tab.

Consequences for this document and the rows:

- Kessik Home has no always-visible Sessions round button and no top Macs button. The reference's Sessions button and its tab jump list apply to the public edition only.
- A job in Kessik Home shows the agent's steps, updates, questions and result in an "agent activity" form. Under the steps, when the job has a session, a quiet "Open the terminal" link opens it. The job card in the chat keeps no terminal button.
- All sessions are one level down: a "Sessions" place in the drawer opens today's Sessions sheet (grouped by state, with Archived inside it).
- New row 95 makes Kessik Home chat-first: it removes the round Sessions button and the top Macs button from Home, adds the drawer place, moves the terminal entry of a job into the job's detail, and builds the agent activity view that the job card, the task sheet and the task thread use.
- The safety rules do not change. The agent never approves a permission prompt, and it sends nothing and spends nothing without the owner's tap. A chip, a voice answer or a heart never approves anything.

## 2. What makes the reference feel polished

The owner's notes name ten things. In short: one stream per channel holds the chat, task updates and cards, and a task opens from its link in place; the working state names the tool in use; a reply lands as one calm block; every reply offers the next step as a chip or a card, and history cleans itself after the person moves on; the chrome floats and the tab bar collapses while reading; a channel's color carries through its icon, bubbles and pickers; risk is said in plain words at the point of choice; undo and quiet confirmation replace dialogs; and a typed task is a hand-off that starts work and asks when it is too vague.

The notes also name what the reference does badly. The owner's "do better" list is binding for Kessik and is mapped in section 4.

## 3. The owner's binding statements

### 3.1 Color per channel

The reference tints a channel's icon, its user bubbles, its pickers and its task subtitle in the channel color, and the new channel sheet recolors its whole icon grid at once when a color is picked. Its main channel is a warm coral. The owner's answers 3 and 4 in item 81 make this a Kessik rule: the accent and the user bubble color are set per channel, in the New and Edit channel sheets.

The default palette has nine entries. Coral is today's `Theme.accent`, so the brand color does not change and Everything keeps it.

| Name | Dark | Light | Default for |
|---|---|---|---|
| Coral | `rgb(1.0, 0.38, 0.36)` (`Theme.accent`) | `rgb(0.85, 0.25, 0.23)` | Everything |
| Rose | `#F07AA8` | `#C2417A` | |
| Plum | `#C77DDB` | `#9140A8` | |
| Violet | `#9C8CF2` | `#5B4AC4` | |
| Blue | `#6FA2FF` | `#2F64D1` | |
| Sky | `#5CC6E8` | `#1C83A6` | |
| Teal | `#4FD1B8` | `#128A74` | |
| Moss | `#A9C46A` | `#5E7A22` | |
| Graphite | `#A3A3AD` | `#5C5C66` | |

The palette leaves out the hues that already mean a state in Kessik: the orange-red of `Theme.danger`, the amber of `Theme.warning` and the green of `Theme.online`. That is why it replaces the nine colors that row 63 listed (which included `Theme.online`, `Theme.warning` and `Theme.textSecondary`).

Rules:

- A new manual channel starts with a random entry other than Coral, and the sheet shows it at once. A project channel that the mini makes gets an entry from a stable hash of the repo name, as `RepoLook` picks its color today.
- The channel color tints: the channel icon (drawer row, channel pill, sheets), the owner's own bubbles in that channel, the send button, selected segments, toggles and pickers on the channel's screens (through `.tint`), the unread dot of the channel's drawer row, and the repo tint of a job card whose repo has a channel.
- The channel color never tints: errors (`Theme.danger`), warnings and "Needs you" (`Theme.warning`), the connected state (`Theme.online`), the agent mark's states (except voice, which item 91 already gives the channel color), destructive buttons, and the signed approval buttons (Approve, Start task, Push). An approval looks the same in every channel.
- The owner's bubble is a tint, never the full color, so the owner's own words never read as an error: dark fill is the channel color at 0.30 opacity over `Theme.surface`, light fill is the color at 0.16 over `Theme.background`, and the text is `Theme.textPrimary`. A test checks 4.5 to 1 for each entry in both modes.
- The send button glyph is white when the color's relative luminance is under 0.45 and black at 0.85 otherwise. A test checks 3 to 1 for each entry.
- Storage follows item 81: on the phone, `UserDefaults` key `channelColor.<channel id>` with the palette name, beside item 91's `agentMark.<channel id>`. Everything uses `channelColor.everything`. An unknown name falls back to Coral. A color that the channel verbs of home-server item 177 return seeds a new channel only; after that the phone value wins.
- API: one environment value, `@Entry var channelAccent: Color = Theme.accent` (the `@Entry` macro back-deploys), set with `.environment(\.channelAccent, color).tint(color)` at the root of the channel's screens.
- The picker: nine 32 pt circles that wrap at accessibility sizes. The selected one has a 2 pt `Theme.textPrimary` ring and a check glyph, so color is not the only cue. A pick gives `.sensoryFeedback(.selection, trigger:)` and recolors the large preview and the icon grid at once with `Theme.Motion.quick`.

Rows: 63 (the palette file, the sheets, the storage, the drawer), 86 (the bubble in the Home chat), 87 (the bubble in the public chat), 68 (the send button in `PillComposer`), 89 (the job card repo tint). **Owner's call A**: the send button follows the channel color. Recommendation: yes.

### 3.2 A reply lands as one block and grows out of the thinking bubble

The owner reports that a reply in the reference arrives all at once, but it expands from the thinking bubble into the reply card, the words fade and grow in, and the last few words write out. There is no jittery token stream. The owner wants this.

Kessik design, for the Home chat (row 86) and the public chat (row 87):

1. While a turn runs, the chat shows one thinking bubble: a capsule about 56 by 36 pt that holds the typing wave of row 86 (or the agent mark once item 91 is wired).
2. When the reply arrives, the capsule and the reply card share `matchedGeometryEffect(id: "turn-\(turnID)", in: ns)`, so the capsule's frame springs to the card's frame with `Theme.Motion.settle` (spring 0.45 s, bounce 0.18). The wave fades out in the first 0.12 s.
3. The text appears with a `TextRenderer` (iOS 18). Each line draws from opacity 0, scale 0.97 (leading anchor) and a 3 pt blur to its final state over 0.28 s, and lines start 0.04 s apart. Past line 12 the lines appear at once.
4. The last five words (or the last line, if shorter) appear one word at a time, 0.05 s apart, after the lines above them. A custom `TextAttribute` marks that run so the renderer can time it. A six-line reply is complete in under 0.9 s.
5. iOS 17: opacity and a 6 pt rise per paragraph with the same timing, and the last words as a plain fade.
6. Reduce Motion: the card appears at its final size with a 0.2 s cross-fade, with no growth and no written ending.
7. The reveal never changes the text, only when it is drawn. A tap on the card during the reveal finishes it at once. VoiceOver gets the whole reply at once and one announcement.

The reference gives no haptic on send or on a reply (owner's answer). Item 83 already added a light send haptic, and row 86 plans a soft reply haptic. **Owner's call G**: keep the soft reply haptic behind the haptics setting. Recommendation: keep it, because it tells the owner that a slow reply has landed while the phone is in hand.

### 3.3 A task link zooms into its own chat window

The owner's favorite behavior: a task named in a reply is a link, and a tap makes the task grow out of the link into its own chat window. Closing it shrinks it back into the link, so the owner keeps their place.

Kessik design (new row 93, with home-server item TBD for the references):

- A job or task that an assistant message names is drawn as a link row under the paragraph that names it: a kind icon, the title and the state word ("Working", "Needs input", "Done"). The link is its own view, because a run of text inside a paragraph cannot be a transition source. The mini sends the references as structured fields with each message (the job or task id, kind, title and paragraph index), taken from tool results and never parsed from model text.
- The link carries `.matchedTransitionSource(id: ref.id, in: ns) { $0.clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)).background(Theme.surfaceRaised) }` (iOS 18). The thread opens with `.fullScreenCover(item:)`, and its content has `.navigationTransition(.zoom(sourceID: ref.id, in: ns))` (iOS 18). The close button and an interactive swipe down both shrink it back into the link; the system draws that.
- iOS 17: a `.sheet` with `.presentationDetents([.large])`.
- The thread is a chat window for one job or task: a close circle; a capsule with the kind icon, the title and the state (a tap opens the task sheet of row 72 as its detail); a finish check circle for a task; then the agent activity of row 95 (steps, updates, questions, the result) as a stream, with the quiet "Open the terminal" link under the steps when the job has a session; and a composer that replies into the job's own topic.
- The same thread opens from a row in Tasks (row 66) and in Work (row 67), with the zoom from that row.

### 3.4 A double tap hearts a message, and in Kessik a heart counts

The reference hearts a message on a double tap, and its long-press menu has a row of reactions. The owner is not sure that the heart changes anything there. In Kessik it must: the home agent studies what the owner hearts and keeps notes of what they love. The owner sees a small "Noted", and an editable list in the memory settings. This data stays on the mini and goes only to local models.

Kessik design (new row 94 on the phone, home-server item TBD on the mini):

- A double tap on any message bubble toggles a heart: `.onTapGesture(count: 2)` on the bubble. Links inside the bubble keep their own buttons, so a single tap on a link still works.
- The heart is a 16 pt `heart.fill` badge at the bubble's top corner in the channel color. It appears with `.symbolEffect(.bounce)` and `.sensoryFeedback(.impact(weight: .light), trigger:)` behind the haptics setting.
- The phone sends the message id only. The text is already on the mini.
- When the mini answers that it wrote or changed a note, a "Noted" caption (`.appCaption`, `Theme.textSecondary`, with a small check) fades in under the bubble, stays 4 s and fades out. A tap on it opens that note. When the heart taught nothing new, no caption shows: the app never claims a learning that did not happen.
- A failed heart springs back out with the `.error` haptic and the inline line "Could not save the heart. Tap to try again."
- A second double tap removes the heart. The note stays; the owner edits notes in the list.
- The long-press menu of row 86 gets "Love" as its first item, the same toggle. Kessik keeps one reaction, the one that counts.
- The list: About me (Kessik's memory page) gets a row "Things you love" with a count. It opens a list of notes, each with the day it was learned and a link to the hearted message. A note is edited in place (at most 200 characters) and deleted with an inline Undo for 5 s, with no confirm dialog. The footer says that the list is learned on the mini from the messages the owner hearts and that only the local models there read it. The phone keeps the list in memory while the page is open and writes no copy to disk.
- Privacy, fixed: hearts and notes live on the mini, are written and read only by local models, and never reach the clean-room writer, a job, a card, a reference, Telegram or a cloud model. A note learned in a tainted topic keeps the taint. Unlike a fact, a note can never be marked as shared with Claude.

**Owner's call F**: a heart on the owner's own message also teaches. Recommendation: yes, because a heart on one's own words says "this matters to me".

### 3.5 A sideways swipe shows the message times

The reference hides the time stamps in the stream and shows them when the person swipes the chat sideways.

Kessik design (rows 86 and 87): times stay hidden in the stream, and day separators stay. A horizontal drag on the message list moves every bubble toward the leading edge by up to 64 pt with the finger (rubber band past 64 pt at a factor of 0.3) and shows each message's time in the space at the trailing edge, centered on its bubble: `.appCaption`, `.monospacedDigit()`, `Theme.textTertiary`, in the locale's short time style. On release the bubbles spring back with `Theme.Motion.settle` (`Theme.Motion.fade` under Reduce Motion). There is no haptic.

The reference uses a swipe right. In Kessik a swipe right from the left edge opens the drawer (item 85) and goes back on pushed pages, so Kessik uses a swipe left, which is also how the system Messages app shows times. **Owner's call B**: swipe left. Recommendation: yes.

The gesture starts only after 12 pt of horizontal travel with the horizontal part more than 1.5 times the vertical, so a scroll always wins. On iOS 18 use `UIGestureRecognizerRepresentable` with a `UIPanGestureRecognizer` that recognizes with the scroll view's pan and fails on vertical movement; on iOS 17 use `.simultaneousGesture(DragGesture(minimumDistance: 12))` with the same ratio test. VoiceOver needs no gesture, because each message's label always holds its time.

### 3.6 A long-press jump list on each tab

In the reference, every tab button has a long-press jump list for its own content. The screen blurs and dims, the pressed tab turns into a round close button, and glass pills rise above the composer, aligned toward the pressed button, with the item that needs the person most nearest the thumb. Where creating is common, a "+" sits beside the close button.

Kessik content per tab:

| Edition | Tab | Jump list, most urgent nearest the thumb |
|---|---|---|
| Home | Chat | Channels with a card that waits, then Everything (with its unread dot), then up to three recent channels, then "All channels" (opens the drawer) |
| Home | Tasks | Jobs and tasks that need input (amber), then up to three open tasks due today; "+" focuses "Add a task" |
| Home | Work | The five newest outputs, each with a small kind tile and the title |
| Public | Sessions | Up to six sessions; Needs input nearest the thumb; "+" starts a new session |
| Public | Remote | No list (one place) |

The owner chose the system iOS 26 tab bar (item 81, answer 1). Whether a long press on a system tab item can show a jump list, from the SDK:

- SwiftUI has `TabContent.contextMenu(menuItems:)` (iOS 18), so a `Tab` can carry a context menu in code.
- UIKit exposes a tab's context menu only through the sidebar delegate (`UITabBarControllerSidebar`, `contextMenuConfigurationForTab:`), and `UITab`, `UITabBar` and `UITabBarItem` have no menu or gesture API. So the menu is sure to show in the iPad sidebar, and it is not known whether the iPhone's compact bottom bar shows it. This is not verified; row 97 tests it in the simulator first.
- If it shows: use it. It is the native form of the same idea. The system blurs and dims the screen and lifts the menu near the tab. Put the most urgent item first and use `.menuOrder(.priority)`, which places the first items nearest the point of touch. A button label with two `Text` views gives a title and a state line.
- If it does not show: no public API detects a long press on a system tab item, and a gesture placed over the system bar's private views would break its hit testing, so Kessik does not do that. The closest native ways are a `Menu(content:label:primaryAction:)` on Kessik's own buttons (a tap does the normal action, a long press shows the menu, as the system Back button does): the drawer button gets the Chat channel list, and in the public edition the Sessions control gets the sessions list. The "needs input" item also goes to a dynamic Home Screen quick action (`UIApplicationShortcutItem`), the app icon's own long-press list.
- On Kessik's own buttons, where a custom overlay is possible, the glass pill form is: `onLongPressGesture(minimumDuration: 0.35)` with `.impact(weight: .medium)`; a `.blur(radius: 12)` on the page plus `Theme.scrim`; pills with `.glassEffect(.regular.interactive(), in: Capsule())` inside a `GlassEffectContainer` (iOS 26; `.regularMaterial` on iOS 17 to 18), rising from scale 0.9 at the pressed button with `Theme.Motion.settle` and 0.025 s between pills; the pressed button's symbol changing to `xmark` with `.contentTransition(.symbolEffect(.replace))`; press-and-slide to a pill and release to open; Reduce Motion as a fade only; an `.accessibilityAction(named:)` on the button for VoiceOver; at accessibility sizes, pills of at most two lines in a list that scrolls.

**Owner's call D**: if the system bar shows no menu on a tab, use the native fallbacks above, or put the custom bar back on iOS 26 to get the exact jump list. Recommendation: the native fallbacks, because the owner chose the system bar for its native behavior.

The system tab bar itself has no row on the board: rows 82 and 84 both leave it to "a later row". New row 96 builds it, so that the tab bar can minimize while reading (section 5).

## 4. The owner's "do better" list

| The reference does | Kessik does | Row |
|---|---|---|
| An Add can fail with no error, and the person taps again | Every add, connect, approve, create and heart shows progress, then a check or an inline error with "Try again", plus the `.error` haptic. Nothing fails silently | 63 (Create), 66 (add a task), 68 (uploads), 89 (Approve), 94 (heart), 97 (cards) |
| The collapsed tab bar expands on a timer, so the control under a finger can change | The tab bar minimizes on scroll down and expands only on a scroll up or a tap, never on a timer: `.tabBarMinimizeBehavior(.onScrollDown)` | 96 |
| No explainer before an OAuth sign-in | Kessik has no OAuth connectors. The same rule applies to every system prompt: an in-app sheet first (what is read, what is written, how to turn it off), then the system prompt at the moment of need | 40 (notifications), 68 (camera), 69 (microphone and speech, already in the row) |
| The finish gesture on a task row has no visible hint | A check circle on every open task row is the finish target, and a leading swipe "Done" with full swipe. The first two times a task list shows, a one-line hint under the first row says how to finish | 66 |
| A typed task always starts work | Return in "Add a task" adds a note. Starting work is a separate "Hand off" action on the row, and a title of one or two words never starts work on its own | 66 |
| A finished voice call leaves a floating card over every tab, and at the largest text size it covers a third of the screen | The end of a voice conversation is one line in the stream only. No floating element over other tabs. Every floating element is checked at AX5 on every tab | 70, 96 |
| Plugin skill text reads like raw prompt text | The Skills row of the plus sheet shows one plain line per skill, with the detail behind a tap | 68 |
| The first call to a new connector is slow with no reason given | When one working step runs past 10 s, a second line under the activity pill says that the first look at a source takes longer | 73 |
| No offline state was seen | A clear offline state, and a message typed offline waits in a queue and sends once, in order, when the link is back | 48 |

## 5. Other behaviors, mapped to rows

| Reference behavior | Kessik form, values and API | Row |
|---|---|---|
| The working state comes in stages: a placeholder dot, a tool pill with an icon, typing dots, then the reply | The same four stages. One SF Symbol per label id from home-server item 184 (thinking `ellipsis`, mail `envelope`, calendar `calendar`, memory `brain`, files `doc.text.magnifyingglass`, jobs `hammer`, working `gearshape`), with `.contentTransition(.symbolEffect(.replace))` between labels | 73 |
| The brand mark changes with the work (a different shape for search, for a pulse) | The agent mark's working pose varies by the label id, and the mark takes an attentive pose while the composer has focus | 98 |
| Chips go away when one is used; older chips and the "Not now" of a card go away when the person moves on | Chips under any message older than the newest assistant message fade out with `Theme.Motion.fade`. A card keeps its primary action and drops its secondary one once a newer message exists | 73 (chips), 97 (cards) |
| Quiet success: the button becomes a check and a count goes up; no toast | The action's own control turns into a check with `.symbolEffect(.bounce)` and `.sensoryFeedback(.success)`. A toast only for an action whose control leaves the screen | 66, 89, 90, 97 |
| Inline Undo in place of a confirm dialog | A deleted row dims to 0.4 in place with an outlined "Undo" capsule at its trailing side for 8 s, or until the next action; then it leaves. Confirm dialogs only where nothing can undo the action | 65, 66, 90 |
| Content fades under floating chrome at the top | `.scrollEdgeEffectStyle(.soft, for: .top)` (iOS 26), a 24 pt gradient mask on iOS 17 to 18 | 84 |
| A round "jump to bottom" button after a small scroll up | Shown when the bottom is more than one screen away (`onScrollGeometryChange`, iOS 18); 44 pt glass circle with `arrow.down`, trailing, above the composer; a tap scrolls with `scrollPosition` | 86 |
| Unread messages sit under a "New" divider | A divider with the word "New" in the channel color above the first unread message, removed when the owner leaves the channel | 86 |
| A long press on a reply lifts it and blurs the rest, with a subtle haptic and a menu | The system `.contextMenu { } preview: { }` gives the lift, the blur and the haptic. Items: Love (row 94), Copy, Select text, Share | 86, 94 |
| Drawer: unread dot per channel, the current channel filled, a tip that shows twice | Unread dot in the channel color; current row `Theme.surfaceRaised`; the tip about channels shows on the first two opens, then never | 63 |
| A badge dot on the menu button for unread channels | The same dot on Kessik's drawer button | 84 |
| New channel sheet: preselected icon and color, Create off until one letter, the name focused, the icon picker inline, Create turns into a spinner, then the new channel opens | All of it, in Kessik's sheet | 63 |
| The channel pill shows a lowercased slug of the name | Kessik shows the name as the owner typed it, truncated at the tail | 73 |
| The channel home page, where "Start here" rows fill the composer placeholder | **Owner's call C**: a tap on the channel pill opens a channel home sheet (name, Purpose, rows that prime the composer) instead of the short menu of row 73. Recommendation: yes | 73 |
| Tasks: skeleton rows, an empty state that offers to fill itself, a quiet "nothing today" state, a collapsed "Resolved" group, swipe Move, Rename and Delete, a rename limit | All of it, in Kessik's Tasks tab | 66 |
| The task detail: what the agent is doing, decisions and updates, last updated, "Needs input" in amber | The task sheet, reachable from the thread capsule | 72 |
| Settings rows carry one or two sentences that say what a setting does and does not do | The haptics switch says what it covers | 92 |
| Voice runs inline over the chat, with a mute caption | **Owner's call E**: voice mode inline over the chat (the chat stays readable, and a card that waits for a tap is in view) instead of the full-screen view of row 70. Recommendation: inline | 70 |
| A card asks to turn on notifications while the person waits | A one-line notice above the composer while a reply is pending and notifications are off, with "Open Settings"; it closes itself when the reply lands | 40, 96 |
| The made-things tab teaches by example prompts that type themselves | The empty Work tab shows example requests that type out letter by letter | 67 |
| The stop control in settings | The paused state shows in the mark and in the composer placeholder | 79 |

Not taken: the plugin marketplace and its moving chip rows (Kessik has no marketplace, duet-gap 5.9), the referral card, lowercased channel slugs, the tab bar's timed re-expansion, the floating voice card, and the silent add failure.

## 6. Rows

New rows, numbered from 93:

| # | Title | Tier | Lane | Waits on |
|---|---|---|---|---|
| 93 | Open a job or task from its link in the chat with a zoom into its own thread | Default (Opus 5.5) | AO | 72, 86, 95, home-server item TBD (references) |
| 94 | Make a heart count: double tap, Noted, and the loved notes list | Mechanical (Sonnet 5.5) | AP | 86, home-server item TBD (hearts) |
| 95 | Make Kessik Home chat-first: sessions one level down, a job's terminal from its detail, and the agent activity view | Default (Opus 5.5) | AS | 84, 89, 78 |
| 96 | Move the shell to the system iOS 26 tab bar | Default (Opus 5.5) | AG | 84, 82, 95 |
| 97 | Add the long-press jump list to each tab | Default (Opus 5.5) | AQ | 96, 63, 66, 67, 88 |
| 98 | Clean up chat cards after the owner moves on, and never fail silently | Mechanical (Sonnet 5.5) | AR | 78 |
| 99 | Give the agent mark a pose for each kind of work | Mechanical (Sonnet 5.5) | AM | 91, 73 |

Rows that get a dated section "Added from the reference observation, 2026-12-10": 40, 48, 63, 65, 66, 67, 68, 70, 72, 73, 79, 84, 86, 87, 89, 90 and 92.

Rows that are in flight get no section. Their additions moved: the card clean-up for row 78 went to row 98; the work poses for row 91 went to row 99; the minimize behavior that row 82 left out went to row 96; and nothing from the reference goes to row 88 (Sessions), because sessions are one level down in Kessik Home and the public edition's Sessions jump list is row 97.

## 7. Owner's calls

- A. The send button follows the channel color. Recommendation: yes.
- B. The times swipe goes left (the reference goes right). Recommendation: left.
- C. A tap on the channel pill opens a channel home sheet. Recommendation: yes.
- D. If the system tab bar shows no menu on a tab, use the native fallbacks. Recommendation: yes.
- E. Voice mode inline over the chat. Recommendation: yes.
- F. A heart on the owner's own message teaches too. Recommendation: yes.
- G. Keep the soft reply haptic. Recommendation: yes.
- H. Where all sessions live in Kessik Home, one level down: a "Sessions" place in the drawer, or a row in Settings. Recommendation: the drawer, under the divider beside Remote, because it is one tap from any tab and the drawer already holds the places that are not tabs.

### Answers, 2026-12-10

The owner took every recommendation above.

- A. Yes. The send button follows the channel color. Signed approval buttons stay the brand red in every channel.
- B. Left. A swipe left shows the message times. A swipe right from the edge still opens the drawer.
- C. Yes. A tap on the channel pill opens the channel home sheet.
- D. Yes. If the system tab bar shows no menu on a tab, use the native fallbacks on Kessik's own buttons.
- E. Yes. Voice mode runs inline over the chat.
- F. Yes. A heart on the owner's own message teaches too.
- G. Yes. The soft reply haptic stays, behind the haptics setting.
- H. The drawer. All sessions live in a "Sessions" place in the drawer, beside Remote.
- Row 96 (the system iOS 26 tab bar) stays on the board.

Rows that read these calls take them as decided. No row asks them again.

## 8. Not verified

- Whether `Tab.contextMenu` shows on the iPhone's compact system tab bar (section 3.6). Row 97 tests it first.
- The cost of a per-word `TextRenderer` reveal on long replies at 120 Hz.
- A `UIGestureRecognizerRepresentable` pan beside a `ScrollView` pan with the ratio test.
- The interactive swipe-down close of a zoomed `fullScreenCover` whose content scrolls.
- Timings of the reference: the owner's screenshots were 1 to 8 s apart, and the reply animation and haptics come from the owner's answers, not from frames.
- That every Home job with a session carries enough to open its terminal from the job's detail (row 95 checks it).
