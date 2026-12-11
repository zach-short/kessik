# 133. Refuse a setting card from a tainted topic, and close the item 106 notes

*Opened 2026-12-11 from the sign-off of item 106 and home-server item 225. Item 225 now sends a `tainted` boolean on every message of `conv` and `thread` and on the turn object. The phone draws a setting card for any stored `change` proposal and does not read the flag yet.*

**Model: Mechanical (Sonnet 5.5). Lane BY. Waits on 106.**

## What to read first

`passoff/106-change-a-setting-by-card-with-undo.md` (prompt, close-out, both fix rounds, sign-off), then `Kessik/Features/Assistant/AppCardView.swift`, `Kessik/Features/Assistant/ChatView.swift` (the card at about line 336), `Kessik/Features/Assistant/AssistantModels.swift` (the message model) and `docs/agent-protocol.md`. The server side is home-server item 225; its close-out describes the `tainted` flag: true when the message's topic read outside text at any turn, also true for no topic or a gone topic.

Session rules: files have no em dashes, no contractions, no emojis, straight quotes. The repo is public: no personal names or private data. Commit only your own files, by name. No Co-Authored-By trailer, no "Generated with". Do not push and do not merge into main. Do not edit PASSOFF.md or HANDOFF.md.

## Why this exists

A sender of mail must never be able to steer even a small change on the owner's phone. The server already refuses a `change` card in a tainted topic; the phone refuses it too, as a second check.

## Do these, in order

1. Decode `tainted` on the message. A `change` card draws only when `tainted` is present and false; a missing field (an older mini) draws no `change` card. `open` cards are unchanged.
2. N2: wire `newerMessageExists` for setting cards in `ChatView.swift`, so an old proposal shows its passed state and no live Change button.
3. N6: remove the default `box:` parameter of `SettingCardView.makeActions` (AppCardView.swift:417), so a caller cannot drop the shared box; pass a box in each test.
4. N7: give `SettingCardView` an `.id` of its change, so one message never reuses another change's box.
5. Tests: a tainted message draws no change card and still draws an open card; a missing flag draws no change card; the passed state hides Change.

## Not in scope

Any server change. Any new setting. Any change to Undo or restore.

## Files it owns

Kessik/Features/Assistant/AppCardView.swift, Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/AgentSurfaceTests.swift, docs/agent-protocol.md

## Hand back

`xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); the same with `-scheme 'Kessik Home'` exits 0; `scripts/check-public.sh` clean. Append `## Close-out, <date>`.

## Close-out, 2026-12-11

Built on branch row-133-build.

- `Assistant.Message.tainted: Bool?` decodes the flag. `Message.appCard(remote:)` draws a `change` card only when `tainted` is present and false. An `open` card ignores the flag. ChatView calls it.
- N2: `AppCardView` takes `newerMessageExists` (ChatView passes `ChatCardRules.newerMessageExists`). `SettingCardView.isPassed` shows "Not changed" with no Change button for an old proposal that was never acted on. A done change keeps its Undo.
- N6: `makeActions` has no default `box`; the tests pass one.
- N7: `SettingCardView` carries `.id(change)` (`SettingChange` is now Hashable).
- Tests: tainted draws no change card and still an open card; missing flag draws none; false draws one; passed state hides Change.
- docs/agent-protocol.md names the `tainted` flag and the client rule.
- Gates: `Kessik` test exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; `Kessik Home` exit 0 (TEST SUCCEEDED); `check-public.sh` clean (personal-words file absent, generic half ran).
- Mutants: `tainted != false` to `tainted == true` killed by testAMissingTaintedFlagDrawsNoChangeCard; `isPassed` forced false killed by testAPassedSettingCardHidesChange. Both reverted.
- Owed: the `Turn` object does not decode `tainted` (the item asked for the message only). The phone does not use the turn flag.

## Sign-off, 2026-12-11

Builder Sonnet 5.5. No separate auditor: Mechanical, 93 lines, no file outside the owned list, no fix round. The board session read the taint diff itself: `Message.appCard` draws a `change` card only when `tainted` is present and false, so a missing flag fails closed; `open` cards are unchanged. Gates: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home exit 0; check-public clean. Mutants killed: `tainted == true` (missing-flag test), `isPassed` forced false (passed-state test). Landed by fast-forward. Open: the `Turn` object does not decode `tainted` (the phone does not use it).
