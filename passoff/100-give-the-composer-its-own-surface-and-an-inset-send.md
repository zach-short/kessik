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
