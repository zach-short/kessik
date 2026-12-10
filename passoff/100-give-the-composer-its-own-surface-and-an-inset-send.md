# 100. Give the composer its own surface and an inset send button

*Opened 2026-12-10, from owner feedback on a phone screenshot of Kessik Home next to the reference app.*

**Model: Default (Opus 5.5). Lane AT. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 100 on the Kessik board (`PASSOFF.md`). Read, in this order: `Kessik/Components/PillComposer.swift`, `KessikTests/PillComposerTests.swift`, the close-outs of items 59, 77, 82 and 83 (`passoff/59-*.md`, `passoff/77-*.md`, `passoff/82-*.md`, `passoff/83-*.md`), and `docs/design/reference-observation-2026-12-10.md` (sections 3 and 7).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.

## Why this exists

The owner compared the Kessik chat box with the reference app on the phone and said: "dont like the native styling on the message bubble and the upload button being not formatted correctly." Two defects:
1. The chat box looks like a stock system control, not like Kessik's own floating chrome.
2. The round send button is not inset in the box. It sits on the right end and reaches the box's edge, so the box and the button do not read as one shape.

## What is fixed

- Owner decision, 2026-12-10: the composer has Kessik's own surface (the same material, stroke and radius as the floating round buttons and the pill tab bar from item 59), not the system glass or a system text field style.
- The send (and voice) button sits inside the pill with the same margin on top, bottom and right, for example 6 pt. It is a circle smaller than the pill's height. The placeholder and the text line up on the pill's center line.
- The layout keeps a slot on the left for the + button (item 68) and a slot before the send button for the mic (item 69). Do not build those buttons; leave the slots so that they drop in without a layout change.
- Item 83's morph and send feedback stay. Item 82's keyboard fix stays: when the box has focus on iOS 26, the same composer shows in a bottom safe-area inset above the keyboard.
- Answer A of the reference observation: the send button fill follows the channel color (`\.channelAccent` when item 63 lands; until then the current accent).

## Do these, in order

1. Run the app in the simulator on the current main (iOS 26 and iOS 18 if you can) and take a screenshot of the chat box at rest and with text. Find why it looks like a system control: the bottom accessory's own glass (item 82, `inAccessory`), a `.textFieldStyle`, or `.glassEffect`. Write the cause in the close-out.
2. Fix it in `PillComposer.swift`. If the cause is in how `Shell.swift` hosts the box (the system accessory), do not edit `Shell.swift`: row 84 owns it and is in flight. Describe the exact change in your report instead.
3. Inset the send button as above. Check at the default text size and at AX5, and with Reduce Motion on.
4. Tests in `PillComposerTests.swift` for each value that can be tested (the inset, the slots).
5. Screenshots after the fix, at the same states as step 1, saved outside the repo; give their paths in the report.

## Not in scope, whoever asks

- The + sheet (item 68), dictation (item 69), the system tab bar (item 96).
- Any change to `Shell.swift`.

## Files it owns

Kessik/Components/PillComposer.swift, KessikTests/PillComposerTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Append a `## Close-out, <date>` section to this file.

## Close-out, 2026-12-10

Built by Default (Opus 5.5) on branch `row-100-build`. Not pushed; the board runner lands it.

**Cause (step 1).** On iOS 26 and later the Kessik Home shell puts the chat box in the system tab bar's `tabViewBottomAccessory` (item 82). There `PillComposer` gets `inAccessory: true` and drops its own surface, so the system draws the accessory's glass capsule under it. That is the "native styling". No `.textFieldStyle` and no `.glassEffect` in `PillComposer.swift` caused it. The accessory has a fixed height of about 46 to 48 pt, and the 44 pt send circle filled it, so the circle touched the capsule's edge. Outside the accessory (the box above the keyboard, the iOS 17 and 18 bar, the public chat) the box already had Kessik's floating surface, but the circle sat only 4 pt from the edge. SwiftUI has no API to remove or restyle the accessory's background (checked in the iPhoneSimulator 27.2 SDK interface: only `tabViewBottomAccessory(content:)`, `tabViewBottomAccessory(isEnabled:content:)` and the `tabViewBottomAccessoryPlacement` environment value).

**What changed (`Kessik/Components/PillComposer.swift`).**

- `PillComposer.Layout`: the pill is 48 pt high on one line, each button slot is a 48 pt square (the tap target), and the visible circle is 36 pt, so the circle has a 6 pt margin to the top, the bottom and the right edge. When the text grows to more lines, the circle stays in the bottom right corner with the same margin. `corner` is half the height.
- The text has `Layout.textLeading` (16 pt) before it when there is no + button, and one line sits on the pill's center line, the same line as the circles.
- The + slot (item 68) leads and the mic slot (item 69) sits just before send. Both are the same size as the send slot (`slotSize(_:)`), so they drop in with no change to the height or the inset.
- `sendFill(enabled:accent:)`: the send fill takes an accent (default `Theme.accent`), so item 63 passes `\.channelAccent` with one line (owner's call A).
- Outside the accessory the surface is `floatingSurface` (the same as the round buttons and the pill tab bar), with no extra padding. Inside the accessory the box adds no second surface (no glass in glass), and its text stops at `accessoryTextLimit` (xxxLarge), because at AX5 the placeholder overflowed the fixed accessory height. A tap moves the cursor into the full box, which grows with every text size.
- Item 83's morph, bounce and send haptic, and item 82's focus path (the same box in a bottom inset above the keyboard), are unchanged.

**Tests (`KessikTests/PillComposerTests.swift`).** Seven new tests: the inset is the same on every side and the circle is smaller than the pill; the corner is half the height; every slot is at least 44 pt; the + and mic slots match the send slot and keep their order; the accessory text limit is not an accessibility size; the text clears the round end; the send fill follows the given accent.

**Checked in the simulator (iPhone 17, iOS 27.2, Kessik Home, assistant on).** Default text size at rest and with two lines of text; AX5 at rest (in the accessory) and with four lines (the full box); Reduce Motion on for the AX5 runs. Screenshots are outside the repo, in the builder's scratchpad (`shots/row-100-before-*.png` and `shots/row-100-after-*.png`). iOS 18 was not run: no iOS 18 runtime is on this Mac.

**What is fixed.** The send circle is inset in the box at every size, and the box has Kessik's own surface everywhere the composer draws one.

**What is owed.**

- The resting box on iOS 26 still sits on the system accessory glass, because `Shell.swift` hosts it there. Row 84 owns `Shell.swift`. The change it needs: in `systemTabs`, drop `.modifier(ComposerAccessory(...))`, and in `systemTabView` put the box in each tab's content, for example `page(item).safeAreaInset(edge: .bottom, spacing: 0) { if showsComposer && !typing { ShellGlassGroup { composerBox(inAccessory: false) }.padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.xs) } }`. The draft lives in `ChatOutbox`, so one box per tab shares the same text. Then `ComposerAccessory` and the `inAccessory` input can go, and the notice offset of 110 pt in `systemTabs` needs a new check.
- With a hardware keyboard in the simulator, the focused box sits over the minimized system tab bar, and the bar shows through its glass. With the on-screen keyboard the box rides the keyboard. Row 84 decides this with the hosting change.
- Send fill: pass `\.channelAccent` when item 63 lands.

## Audit, 2026-12-10

Opus 5.5 audit: non-blocking. Gates on the merge with main: Kessik 480 tests, only the known image test fails; Kessik Home 153, 0 failures; check-public clean (generic half). N1: the layout tests check constants, not view geometry; the screenshots are the layout proof for now. N2: in the iOS 26 accessory the box is about 46 pt, so the margin is about 5 pt; item 95 moves the box out of the accessory. N3: the square tap slots reach a little past the round ends; no harm. Landed by a merge commit.
