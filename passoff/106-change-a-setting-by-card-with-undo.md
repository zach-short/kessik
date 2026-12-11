# 106. Change a setting by card, with Undo

*Opened 2026-12-10, from the scope of item 103 and the owner's answers of the same day.*

**Model: Mechanical (Sonnet 5.5). Lane AZ. Waits on 105.**

## Who you are and what to read first

You are the builder of item 106 on the Kessik board. Read `docs/design/agent-places-and-settings-2026-12-10.md` in full, including "Answers, 2026-12-10" at its end. It is the design; this file names your part.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius.
- No model ever approves a permission prompt. Every change the agent proposes needs the owner's tap. Class `deny` entries are never actionable.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

The owner wants the agent to reach every part of the app and propose a card for it ("turn on dark mode", "show me archived chats", "show me where the help section is", "change x task to opus", "change x task's thinking mode"), with no hand-kept list on the agent side: each feature describes itself once, where it is defined.

## What is fixed and what to do

Row K-B in section 8: the settings card on item 98's action bar, showing the old and the new value and the reason line, changing the setting only on the owner's tap, with Undo in the done state. The settings in section 4.2, including Appearance (dark, light, system) and the Remote tab switch; the Assistant switch stays deny. A tainted topic's message shows no settings card.

## Files it owns

Kessik/Features/Assistant/AppCardView.swift, Kessik/Features/Assistant/ChatCardView.swift, KessikTests/AgentSurfaceTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Take simulator screenshots of each new card and name them in the close-out. Append a `## Close-out, <date>` section to this file.

## Close-out, 2026-12-11

Built on branch `row-106-build`. Gates:
- `xcodegen generate`: project created.
- `xcodebuild test -scheme Kessik`: exit 65, 268 tests, only `ImageUploadTests.testOtherImagesBecomeJPEG` failed (the known one).
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, 268 tests, 0 failures.
- `scripts/check-public.sh`: exit 0, clean.

What changed:
- `AppCardView.swift`: new `AppSetting` enum (appearance, haptics, terminal colors, cursor, cursor blink, text size, font, Remote tab), one exhaustive switch each for id, title, page, symbol, summary, allowed values, label, read and write. New `SettingChange` and `SettingCardView`: old and new values line, optional note ("System follows the phone"), reason line, Change and Not now, "already" state with an Open page link, done line with Undo. `AppCard.make` draws a setting card only for a `change` entry with one allowed `value` and nothing else; a `deny` entry still draws none. `AppCard.target` is now optional (nil for a setting card), so `ChatView.swift` needed no edit.
- `ChatCardView.swift`: `ChatCardActions` gained `undo` and `undoneLine`; `ChatCardActionModel` gained `undo(_:)`, `undone`, `undoFailure`; the done state shows the line with an Undo button that runs once.
- `KessikTests/AgentSurfaceTests.swift`: 10 new tests (entries, manifest, card validation, deny, storage, undo once, undo failure) and the manifest class check now expects open, change, deny.

File outside the owned list: `Kessik/App/AgentSurface.swift`, two lines. `AppSetting` joins `sources` (Home only) and `published` now holds `.change`, so the manifest carries the settings. Without it the model could not propose them.

Owed:
- Simulator screenshots of the new cards: not taken. The card shows only after a live model reply that proposes a setting, and the mini does not yet publish `change` proposals (home-server row 200 must accept class `change`). Previews exist in `AppCardView.swift` (Theme, Text size).
- Tainted topic: the phone has no taint flag on a message, so the "no settings card in a tainted topic" rule is held by the mini (it stores a class `open` card only). The phone side cannot enforce it until the message carries the flag.
- Passed state (`newerMessageExists`) is not wired for setting cards: `ChatView.swift` is not in the owned list. The Not now button still works.
- `docs/agent-protocol.md` line 305 still says the client sends `open` and `deny`; update it to `open`, `change` and `deny`.

## Fix round 1, 2026-12-11

- B1 fixed. Change snapshots the raw stored value (`AppSetting.snapshot`) before it writes. Undo calls `AppSetting.restore`, which skips the allowed-list check, puts the raw value back (nil removes the key) and verifies it. A restore that did not hold, or an Undo with no Change behind it, throws, so `undoFailure` shows. An imported palette id and an imported font family now restore as stored. Change keeps the allowed-list check.
- N1 fixed. The card actions are now `SettingCardView.makeActions`, tested for Change, Undo, Undo once, imported palette, imported font, a key never set, and an Undo with nothing to restore.
- N3 fixed. `docs/agent-protocol.md` line 305 now says `open`, `change` and `deny`.
- Mutants run, both killed: Undo writes the new value (4 tests failed); Undo uses the checked write of the old slug or string (imported palette, imported font and unset-key tests failed).
- Gates: Home exit 0; public exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG`; check-public clean.
- N2 stays owed (card state on redraw, old proposals keeping a live Change button; needs `ChatView.swift`).

## Fix round 2, 2026-12-11

- B2 fixed. The snapshot box is now `@State` in `SettingCardView` and is passed to `makeActions`, so a redraw between Change and Undo keeps it.
- N4: a test with a defaults stub that ignores writes once frozen expects Undo to throw ("Could not undo.").
- N5: Undo tests for a stored Bool (cursor blink) and a stored number (text size).
- Mutants, both killed: restore always returns true (`testARestoreThatDoesNotHoldMakesUndoThrow`); a fresh box per `makeActions` call (`testARedrawBetweenChangeAndUndoKeepsTheSnapshot`).
- Gates: Home exit 0; public exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG`; check-public clean.

## Sign-off, 2026-12-11

Builder Sonnet 5.5; auditor Opus 5.5, three audits (trigger: diffstat over 300 lines and a file outside the owned list). Round 1 fixed B1 (Undo did not restore an imported palette or font). Round 2 fixed B2 (the Undo snapshot was lost on a redraw). Audit 3: non-blocking. Gates: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home exit 0 (275 tests, 1 skipped); check-public clean. Landed on main at 39e8811 by fast-forward. Open, moved to item 133: N2 (card state after the lazy list drops a row; old proposals keep a live Change button), N6 (the default box parameter at AppCardView.swift:417 lets a caller drop the shared box with no compile error), N7 (no `.id` on SettingCardView for its change), and reading the new `tainted` flag from home-server item 225.
