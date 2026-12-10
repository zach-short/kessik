# 11. Add the bridge client and shareable preferences in About me

*Opened 2026-12-10, out of design row 11 of the calm workflow design (`/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, section 10), by the Phase 2 board writer.*

**Model: Default (Opus 5.5); Deep review. Lane C. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 102, 4, /Users/zachshort/Developer/home-server/passoff/README.md item 105.**

## Who you are and what to read first

You are the builder of item 11 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `kessik` at `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md`, sections 2.4, 2.5, 2.7, 6.2 (About me row) and 8.1, and the row for design row 11 in section 10. The design is approved. Do not change it, and do not reopen its decisions.
3. `/Users/zachshort/Developer/zach-short/kessik/docs/design/fable-review-2026-12-10.md`, items A4 and A6. Where the review and the brief disagree, the review wins.
4. `/Users/zachshort/Developer/zach-short/kessik/README.md` and, if it exists, `/Users/zachshort/Developer/zach-short/kessik/CLAUDE.md`.
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

## Facts for this item

- Repository: `kessik` at `/Users/zachshort/Developer/zach-short/kessik`.
- Tier: Default (Opus 5.5); Deep review. Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.
- Screen cost: one element.
- Password to go live: no. You never run `sudo` in any case.
- Deep review: yes. Before the item closes, an independent Deep (Fable 5.2) reviewer reads the diff in its own worktree, read-only. Fix its findings or record in the close-out why one stands.

## The change

Design row 11 says:

> Bridge client and shareable preferences in About me (A4). A `BridgeLink` that runs the bridge CLI over the admin login and signs level 3 and 4 requests with the Enclave key; a "Share with Claude" switch on each fact that calls `prefs-add` and `prefs-del`; register the approval key once. Kessik Home only.

The design's own gate for the row: Kessik tests; screenshots of About me at default and AX5.

Row numbers inside the quoted design text are design row numbers. A kessik, claude-home, library or personal-config design row keeps its number on the Kessik board; home-server design row N is item N plus 100 on the home-server board (design row 6 is home-server item 106). Design row 0 was the Phase 2 board writer's step: it wrote both boards, but it did not set `gateCommand` in any `.personal-config.json`.

## What is fixed

- The design sections named above are approved. Build them as written; a disagreement goes in the hand-back, not into the code.
- Review items A4 and A6 are settled rules for this work.
- Kessik Home only: the new code compiles only under `KESSIK_HOME` once item 22 adds the flag. Until then, keep it inside the Assistant feature folder so item 22 can exclude it in one place.
- Level 3 and 4 requests and every permission decision carry a Secure Enclave signature over `(kind, target, nonce, time)` (design 2.4). Kessik already makes Enclave keys (`Kessik/SSH/EnclaveKey.swift`).
- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF. Do not turn any of them on in code defaults, in `agent-policy.json`, or in a fixture that a live run reads.
- No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.

## Files it owns

- `Kessik/Features/Assistant/BridgeLink.swift`
- `Kessik/Features/Assistant/FactsView.swift`
- `Kessik/Features/Assistant/AssistantModels.swift`
- `KessikTests/BridgeTests.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Steps

1. Check your model against the tier above. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board. If one is not, stop.
2. Work in a worktree of kessik. If the coordinator did not put you in one, run `wk config show` in `/Users/zachshort/Developer/zach-short/kessik`. wk is not on for kessik on the mini today (design 2.8); then use `git -C /Users/zachshort/Developer/zach-short/kessik worktree add /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/item-11 -b item-11 main`. If wk is on, read `~/.claude/reference/wk.md` and use `wk new 11`.
3. Read the files you own as they are now, and the design sections above, before you write code.
4. Make the change in "The change", clause by clause, inside the files it owns.
5. Add the tests that the design gate names: Kessik tests; screenshots of About me at default and AX5. Tests use synthetic data only.
6. Run the gate commands in the hand-back until they are green.
7. Take simulator screenshots of every screen this item changes, on the iPhone 17 simulator, at the default text size and at accessibility-extra-extra-extra-large: `xcrun simctl ui booted content_size accessibility-extra-extra-extra-large`, then `xcrun simctl io booted screenshot <file>`; set it back with `xcrun simctl ui booted content_size large`. Check each one against design section 6 (Calm pages): the 6.1 practices, the 6.2 row for that screen and the copy rules. No clipped label, one state at a time, no hostname or IP address outside Edit Mac, no private names.
8. Ask for the Deep (Fable 5.2) review of your diff, in its own worktree, read-only. Fix what it finds, or record why a finding stands.
9. Write the close-out and commit, as the hand-back says.

## Rules for this session

- Auto-answers, auto-starts, credential paths and App Store uploads ship OFF.
- Real job tests run only in `~/Developer/sandbox/kessik-test`, with the `haiku` model.
- Never run `sudo`, and never type a password. Anything that needs one is a step for Zach in the close-out.
- Never approve a permission prompt for Zach.
- Kessik gate: `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`. It is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (xcodebuild then exits 65). Any other failure is red.
- Documents you write follow `~/.claude/reference/writing-style.md`: no em dashes, no contractions, no emojis, straight quotes. Code follows the repository's own style.
- Never `git add -A` or `git add .`; stage your own files by name.

## Out of scope

- The other items in lane C (12, 13, 18, 19, 34, 35, 42, 44, 46, 47, 48, 50), and every other item on either board.
- Any change to the design file or the review file.
- Turning on any switch that ships off, and any Zach step in design section 8.7.

## Hand-back

Gate commands, run from the worktree root unless the line changes folder:

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```

The Kessik test run is green when the only failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (exit 65).

What Zach should see in the close-out: each gate command and its result; the design gate for the row: Kessik tests; screenshots of About me at default and AX5; the screenshot file paths at both text sizes, and one line per screen on how it meets design section 6; the Deep review's findings and what was done with each.

Close-out: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Add one line to the log in `/Users/zachshort/Developer/zach-short/kessik/HANDOFF.md`: `- <date> · closed item 11`. Mark the row `DONE, <date>` on `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`.

Commit: stage only your own files by name. In each repository you changed, `git add <path> ...` for the files this item owns, then commit with a message that names the change. No `Co-Authored-By` trailer and no "Generated with" line. Then stage this item file and the board by name and commit them in the board's repository (`PASSOFF.md` and `HANDOFF.md` are hidden by a global ignore rule on this Mac, so use `git add -f PASSOFF.md HANDOFF.md`). Once the commit exists, the row becomes `COMMITTED, <date>, <short hash>`. Landing and pushing follow `~/Developer/zach-short/library/autonomy.md` for the repository.

## Close-out, 2026-12-10

Built on 2026-12-10 by Opus 5.5 (the assigned Default tier) on branch `row-11-build`, from main 76bca07. The Deep (Fable 5.2) review, the board, the log line and the land are the orchestrator's steps; this section does not record them.

### Gates

- `xcodegen generate`: done.
- `xcodebuild test -scheme Kessik ...`: exit 65. KessikTests: "Executed 277 tests, with 1 failure", the failure is `ImageUploadTests.testOtherImagesBecomeJPEG` (the known one). KessikHomeTests: "Executed 91 tests, with 1 test skipped and 0 failures". The skipped test is the fixture writer below, which runs only when asked. Green.
- Signer against the bridge verifier: `TEST_RUNNER_BRIDGE_FIXTURE_OUT=<file> xcodebuild test ... -only-testing:KessikHomeTests/BridgeTests` wrote 24 payloads (12 tap at level 3 for `breaker-off`, 12 biometric at level 4 for `send-message`) made by `Approval.sign` and `Approval.keyLine`. home-server `bridge/signature.py` (`parse_keys`, `parse_payload`, `verify`), run read-only with `python3 -I -B`, accepted all 24. It refused, for each one: one changed bit, another host id, the high-s form, and the tap key at level 4. One of the 24 is pinned in `BridgeTests.testVectorCheckedByTheBridgeVerifier`, so a format change on either side turns the test red.

### What changed and why

- `AssistantModels.swift`: `Bridge` (request lines from a fixed verb set with a base64url payload, the command `"$HOME"/Services/home-bridge/bin/bridge <line> || true` so a refusal keeps its JSON line, reply decoding, the preferences export reader, the bridge's own text rule for a preference) and `Approval` (the item 105 format: `kessik-approval-v1\n<host>\n<kind>\n<target>\n<nonce>\n<time>\n`, every field checked first; IOPlatformUUID read from `ioreg`; low s, n - s when s > n/2; the payload with exactly kind, target, nonce, time and sig; the `approval-keys.txt` line `<tap|biometric> ecdsa-sha2-nistp256 <blob> kessik-approval`; the key a level needs, never below the kind's floor or level 3).
- `BridgeLink.swift` (new): runs the bridge over the admin login (`MacLink`), with the key or saved password only; it never asks for or saves a password. `preferences`, `share` (`prefs-add`), `unshare` (`prefs-del`), `breakerOff` (signed, level 3) and `signed(kind:target:level:reason:)` for later items. `ApprovalKey`: two Secure Enclave P-256 keys, apart from the SSH login key. `tap` has `.privateKeyUsage` only (level 3); `biometric` has `.privateKeyUsage` and `.biometryCurrentSet` (levels 3 and 4), and Face ID runs before the signature, as in `EnclaveKey.unlock`. The Keychain holds only each key's Enclave handle; no private key is ever exported. Errors go through `SSHSession.calm`; a bridge refusal shows one fixed sentence and keeps the raw text out of the UI.
- `FactsView.swift`: a "Share with Claude" switch on each fact. Turning it on asks once, then calls `prefs-add` with the fact's text; turning it off calls `prefs-del`. A shared fact shows "Shared with Claude" as its subtitle. When a shared fact is edited or deleted, its old line is removed from the shareable file; the new text is shared only by Zach's own tap. A "Claude" section lists shared lines that match no fact (each with a switch to stop sharing) and the "Approval key" row, which opens a sheet: "Make keys", then the two lines to copy into `approval-keys.txt`, with "Make new keys" behind a confirmation. Kessik never writes the library itself. The page sentence is now "3 facts. Only the model on your Mac reads them, unless you share one with Claude." The personal placeholder in the new fact sheet is now "My gym closes at 10 pm" (design 8.1). A Debug-only launch argument `-KessikSampleFacts` shows synthetic facts, for screenshots on a simulator with no Mac.
- `KessikTests/BridgeTests.swift` (new): 17 tests, synthetic data only.

### Files outside "Files it owns"

- `project.yml`, 2 lines: `BridgeTests.swift` added to the KessikTests excludes and the KessikHomeTests includes, as the comment there asks for every test file that uses Assistant code. Without it the new test file does not compile in the public test bundle.

### Screenshots (`/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-11/`)

- `aboutme-default.png`, `aboutme-ax5.png`, `aboutme-switches-ax5.png`, `aboutme-claude-ax5.png`: one sentence states the page; status is the subtitle, not a badge; the switches use the green, not the accent; labels wrap at AX5 and none is cut; no hostname, address or private name.
- `approvalkey-default.png`, `approvalkey-ax5.png`: the sheet scaffold, one filled button, one sentence of context, wraps at AX5.

### Decisions a reviewer should check

- A fact is shared when a preference has its exact text (after trimming). Kessik reads the shared list from `export/preferences.json` (the bridge's export). Any reply that is not a clean list, the `{"unreadable": true}` marker included, hides the switches and shows one sentence. A job can write that export (review F6 of item 101), so the switch state is a display that a job could falsify; it cannot make Kessik share anything, because only Zach's tap calls `prefs-add`.
- Level 3 uses the tap key, which signs with no prompt while the phone is unlocked. Level 4 (or a kind whose floor is 4) uses the biometric key.
- `MacLink.run` has a 20 second timeout. A slow `git push` in `prefs-add` could time out after the push worked; the next load shows the true state.

### Not verified

- A real Secure Enclave signature: the simulator has no enrolled Face ID, so "Make keys" stops with "Set up Face ID on this iPhone first." The signed bytes, low s and line format are proven with software P-256 keys against `bridge/signature.py`.
- A live `prefs-add`, `prefs-del` and `breaker off` against the installed bridge: no Mac answers on the simulator.

### Still owed

- The Deep review of this diff.
- Zach's steps: on the phone, About me, Approval key, Make keys; copy the two lines into `approval-keys.txt` in the library and push. Until then every signed action is refused by the bridge.
- `BridgeLink` is not yet called for permission decisions or starts (items 12, 13).

### Fixes at land (Deep review by Fable 5.2, no blocking finding)

The sharing rules moved out of the view into `FactSharing` (FactsView.swift) behind a `PreferenceBridge` protocol, so they test with a fake bridge. That seam did not exist before, so the new tests could not fail first on the old code; instead a mutation run (reload removed after a failed call, `load` clearing the message, the unknown-list sentence removed) turned 4 of the 6 new FactSharing tests red.

- Finding 2: after a share or unshare that throws, the list is read again before anything else, and the switches hide until it is known. A share runs only while the list is known and does not already hold the text, so a second `prefs-add` never follows an unknown first one. Tests: `testFailedShareReadsTheListAgainAndSendsNoSecondAdd`, `testFailedUnshareKeepsTheSwitchOn`.
- Finding 3: a failed stale-line `prefs-del` sets `FactSharing.message`, which reading the list never clears; the next share or unshare that works clears it. Test: `testFailedStaleUnshareKeepsItsMessageAfterALoad`.
- Finding 4: when the list is unknown, editing (text changed) or deleting a fact shows "The old text may still be shared with Claude. Check the Claude section when it shows again." Test: `testUnknownListTellsThatTheOldLineMayStillBeShared`.
- Finding 5: `Approval.HostPin` pins the Mac's host id on the phone at first use, keyed by the saved Mac's id. A different id is kept as pending and nothing is signed; the Approval key sheet shows "Trust this Mac's new id", one tap. Test: `testHostPinPinsAtFirstUseAndRefusesAChangedID`.
- Finding 7: `testEditingNeverSharesTheNewText`, `testFailedUnshareKeepsTheSwitchOn`, and `testAnotherFactWithTheSameTextKeepsTheLineShared`.
- Label: the switch label says the state ("Shared with Claude" when on, "Share with Claude" when off); the subtitle shows the source and time. `aboutme-default.png` is taken again.

### Recorded, not fixed

- Finding 1: the `prefs-del` id comes from `export/preferences.json`, which a job can write. The real fix is a bridge verb that reads origin/main, or `prefs-del` with id and expected text checked by the bridge: a home-server item, Zach decides.
- Finding 6: clock skew between the phone and the Mac gives a refusal that does not clear until the clock is right. Items 12 and 13 must call `BridgeLink.signed` only from a tap handler, because the tap key signs with no prompt.
- The reuse of the evaluated LAContext for the biometric signature is not verified on a device.

Sign-off, 2026-12-10: built by Opus 5.5 on row-11-build. Deep review by Fable 5.2: no blocking finding; findings 2, 3, 4, 5, 7 and the label fixed at land with no further Deep review; 1 and 6 recorded. Accepted extra file: project.yml (2 lines). Not verified: a real Secure Enclave signature and Face ID on a device; live prefs-add, prefs-del and breaker off. Zach's step: About me > Approval key > Make keys, then add the lines to approval-keys.txt after the key pin decision.
