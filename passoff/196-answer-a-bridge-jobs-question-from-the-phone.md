# 196. Answer a bridge job's question or permission request from the phone

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator as a child of item 13, after a reconciliation of items 12 and 13 against main (12a692b). Item 13 stays OPEN for the "Answered for you" lines, which need home-server item 109 and an owner decision.*

**Model: Default (Opus 5.5); Deep review (a permission Allow from the phone). Lane C2. Waits on 195 and home-server item 108 (landed on home-server main 2430b9b, locally).**

## Why this exists

Home-server item 108 gives a bridge job's questions and permission requests to the phone: `bridge pending` lists them (with `input_chars`, `input_cut` and `input_sha256` for a permission input) and `bridge reply` takes the owner's answer, signed for a permission request. Item 195 lets Kessik start jobs through the bridge (setting OFF by default). Kessik cannot yet show or answer what such a job asks: item 113's sheet reads the pane and deliberately has no buttons for permission prompts.

## What is fixed

1. For a bridge job (one item 195 started), the Answer tap on its task line (item 128's tap-only rule) opens a question card built from `bridge pending`, not from the pane: the job, the question, its choice rows, and a reply field (one line, at most 2000 characters for free text with a choice question, 500 for a plain reply; the bridge's limits), sent through `bridge reply`.
2. A permission request shows the tool and its input as plain text, with Allow and Deny. Both are signed with the phone's approval key (as item 195 signs a start), for that request only. When `input_cut` is true, Allow is not offered: the card says the input is too long to show and to answer on the Mac; Deny is still offered.
3. "Answer on the Mac" releases the hook, so the normal dialog shows on the Mac.
4. Jobs started the old way keep item 113's pane path unchanged.
5. Every answer shows the bridge's own result word on the card (answered, refused with its reason, too late); nothing is retried silently.

## Files it owns

Kessik/Features/Assistant/QuestionCardView.swift (new), Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/AssistantModels.swift, Kessik/Features/Assistant/TaskLine.swift, KessikTests/BridgeTests.swift

## Done when

The Kessik gates are green. Tests against recorded `pending` and `reply` JSON: a choice question sends exactly the chosen label; a free-text reply over the limit is refused before sending; an Allow is signed for that request id and job only and is never offered for a cut input; a Deny is signed; "Answer on the Mac" sends the release; an old-path job never calls `pending` or `reply`. Mutants: Allow offered on a cut input, an unsigned Allow, a reply to another request id, each fail a test. A live answer through the installed bridge is owed to the owner.

## Close-out, 2026-12-16

Built on Opus 5.5, branch row-196-build, from main 1f56f2c. Code commit 3ec5ea2. Deep (Fable 5.2) review not run yet.

What was already present: the bridge client and signing (`BridgeLink.signed`, `Approval.message`/`sign`, kinds `permission-allow` and `permission-deny` at level 3 in `Approval.floors`), item 195's record of a bridge job (`JobGitCheck.Record.clone`), item 128's Answer tap and pill (TaskLine.swift `AnswerHereButton`, `AnswerPillState`; ChatView `chooseAnswer`). Nothing read `bridge pending` or sent `bridge reply`: on main `Bridge.verbs` held neither verb.

What changed and why:
- AssistantModels.swift: `pending` and `reply` verbs (`reply` needs a payload). The `pending` and `reply` shapes of home-server bridge/reply.py, and pure builders: `choicePayload` (option indexes; the bridge copies labels from its own copy), `freeTextPayload` (1 to 2000 characters, one line, no control or format character, as `check_free_text`), `plainPayload` (`JobReply.check`, 500), `releasePayload`, `permissionPayload`. `allowRefusal`: an Allow is offered only when `input_cut` is false, `input_chars` equals the shown input's length, its SHA-256 equals `input_sha256`, and the bridge's `target` equals `job-<N>:<rid>`. `permissionPayload` refuses an Allow that fails that check, and any approval whose kind or target is not this decision on this request.
- BridgeLink.swift: `QuestionCalls` and `LinkQuestionCalls` (pending, reply, sign with level 3 as item 195 signs a start).
- QuestionCardView.swift (new): `AnswerTapRoute` (a bridge job opens the card and never takes the pill; an old-path job takes the pill and never opens the card), `QuestionCardSend` (one send, no retry, the bridge's result as one word: Answered, Allowed, Denied, Released, Sent, Too late, Refused, Not sent, Not confirmed), and the card: the task, its oldest open request, choice rows, a reply field, Allow and Deny with the input as plain monospaced text, Answer on the Mac.
- ChatView.swift: bridge jobs are the live jobs with a noted clone. While one exists, the chat reads `pending` every 20 s on the admin login when it is already connected to this chat's Mac (it never connects for it). A bridge job with an open request shows as needing input and offers Answer; the tap opens the card, which reads `pending` again. Bridge jobs are left out of the pill's answerable jobs. With no bridge job nothing reads `pending`.

Evidence:
- Recorded JSON: the `pending` line and the reply words in the tests were printed by the bridge's own code (home-server main 4842593: `decide.open_request`, `reply.pending`, `reply.run`, `decide.write`) in a temporary state folder.
- Byte match: `testThePermissionTargetIsByteForByteTheBridges` compares `Approval.message` for `job-7:Rq_7-abcDEF0123456789xyz` with the bytes `signature.message(...)` printed. Further, `testWritePermissionFixtureForTheBridgeVerifier` wrote three reply lines signed with fresh P-256 keys (one Allow, two Denies, one on a cut input); the bridge's `parse_keys`, `parse_payload` and `verify` accepted all three, with kind and target equal to `permission-<decision>` and `reply.permission_target(job, rid)`, and refused each with a changed target ("ok 3 of 3").
- Baseline on main: 0 of 3 request kinds (choice, permission, release) could be answered from the phone for a bridge job. Result: all 3, plus the plain reply.
- Mutants, each failing a test: Allow offered on a cut input (`mayAllow` true for a cut input; testACutInput..., run alone, 2 failures); an unsigned Allow (send skips the signature; testAnAllowIsSigned..., testTheBridgesResultWord...); a reply to another job's request (the job filter in `Bridge.requests` and the job check on release removed; testPendingFromTheBridge..., testARequestOfAnotherJob..., testAnswerOnTheMac...).
- Gates: xcodegen ok; check-public clean; Kessik Home 699 tests, 2 skipped, 0 failures, exit 0 (308 s); Kessik build succeeded; git diff --check clean.

Decisions for the owner (each a one-line reversal):
- An Allow signs with the app unlock context, as item 195's start does, so it may show no second Face ID prompt. A fresh prompt for each Allow needs `BridgeLink.signed` to take no app context.
- The brief's "sends exactly the chosen label": the bridge's reply takes option indexes and maps them to its own labels; the test shows the index sent is the tapped label's (UIKit).
- A bridge job is known by the clone this phone noted at its start. A bridge job started from another phone takes the old path.

Not verified: the card on screen (no simulator screenshots at either text size); the plain reply mode is reachable only when the job list marks a bridge job waiting, which needs the job-event hook in bridge job settings (item 195's note), and the bridge's checked send needs a `stop` event too.

Owed: a live answer through the installed bridge (a choice, a free text, a release, a signed Allow and Deny, and a cut input) in ~/Developer/sandbox/kessik-test, by the owner; the Deep review.

## Fix round 1, 2026-12-16

Deep (Fable 5.2) review: one blocking finding (B1) and N3; everything else held. Fixed in 1b13794.
- B1: Allow was offered for an input with direction marks that Core Text draws in another order than the bridge runs it. `Bridge.allowRefusal` now refuses an Allow when the input holds any scalar in Cc (every one, newline and tab included: the input is JSON from `json.dumps`, which escapes them, so a raw one is never expected), Cf, Zl, Zp, Cs, Co or Cn. The card says why and to answer on the Mac; Deny still works. The card also draws each such scalar as a visible `<U+XXXX>` (`Bridge.visibleInput`). `freeText` uses the same set (`Bridge.hiddenScalar`). Test: the bridge's own pending line from the review (not cut, length and hash match) gives no Allow, no signature and no reply, and a signed Deny goes through; each hidden kind refuses alone; a plain input still allows and draws unchanged. Mutant (the check removed): the test fails (Allowed, signed).
- N3: `JobGitCheck.noteStart` with no clone (a tmux start, its only such call) now clears a clone that an earlier bridge attempt noted, so the job is an old-path job again. Test: testATmuxStartClearsAnEarlierBridgeClone.
- `LinkQuestionCalls.pending` no longer connects; it reads only on a link that is already up.
- Gates: Kessik Home 701 tests, 2 skipped, 0 failures, exit 0; Kessik build succeeded; check-public clean; git diff --check clean.

## Fix round 2, 2026-12-16

The Fable verifier confirmed B1 closed and found B1b: a plain right-to-left letter (Bash `echo א ; . ./2 # 1`, drawn as `echo 1 # 2/. . ; א`) and invisible marks outside the round 1 set (U+034F, U+FE0F, U+180B, U+3164, U+00A0) still got an Allow. Fixed in 19c826b, per the coordinator's decision (reversible):
- `Bridge.allowRefusal` offers Allow only when every scalar of the input is printable ASCII (U+0020 to U+007E). Anything else: "The input has characters that may not show as they run, so you can allow it only on the Mac. Deny still works here."
- The card draws every scalar outside printable ASCII as a visible `<U+XXXX>` (`Bridge.visibleInput`), on every permission card; an input that can be allowed holds none, so it draws unchanged.
- The label says "Input, in full" whenever the input is not cut, refused or not; "Start of the input" only for a cut input.
- The recorded small permission input is now ASCII ("List files", 82 characters, hash recomputed by the bridge's `decide.permission_input`); the old one with "é" is now among the refused cases.
- Tests: testOnlyAPrintableASCIIInputOffersAllow (the bridge's rtl line and each of the five marks: no Allow, no signature, no reply, a signed Deny works; an ASCII input allows). Mutant (back to the round 1 set): 51 failures in two tests.

## Fix round 3, 2026-12-16 (owner decision)

The owner decided: "Resolve row 196's remaining display ambiguity before enabling signed phone approvals." Deep (Fable 5.2) blocking finding B2 at 9ab90cd: a space at a wrap point draws as nothing, so `rm -rf ~/ aaaa...` (60 a's; bash gets `~/` and a file) and `rm -rf ~/aaaa...` (one argument) both got an Allow and laid out row for row the same in Core Text at 115 of 115 width and size pairs (200 to 420 pt, 11 to 33 pt). Fixed in 095f5e4, per the coordinator's decision (reversible):
- QuestionCardView.swift: `PermissionInputDrawing` draws every space of a permission input as a dimmed middle dot (U+00B7, `Theme.textTertiary`) on top of `Bridge.visibleInput`. U+00B7 is not printable ASCII, so no allowable input holds one, and a real one in an input draws as `<U+00B7>`. On printable ASCII the drawing is one to one and holds no whitespace, so no wrap can hide a character. The label reads "Input, in full, · marks a space" when the input has a space. AssistantModels.swift is untouched (item 199 holds it); its `visibleInput` comment ("drawn unchanged") now describes only that function, not the card.
- Test: testEverySpaceOfAPermissionInputIsDrawnSoTwoCommandsNeverDrawAlike. Both B2 inputs pass the Allow check and draw differently; Core Text (Menlo, in the test on the simulator) lays them out apart at 115 of 115 pairs, and the rows joined give back every drawn character. Also: a space at the start, at the end, runs of spaces, only spaces, a 4002-character input (wrapped at 200 pt, 33 pt, nothing lost), and 300 fixed pseudo-random printable ASCII inputs: one mark per space, nothing drawn is whitespace, no two inputs draw alike, the attributed text draws the same characters. A real middle dot gets no Allow.
- Reviewer's measurement rerun on the drawn strings (scratchpad 196-fix3/main3.swift, log 196-fix3-coretext.log): fix 0 of 115 pairs identical, 0 pairs losing a drawn character; mutant (spaces plain) 115 of 115 identical, as the review found.
- Mutant (spaces drawn plain in both `text` and `attributed`): the test fails, 732 failures (laid out apart 0 of 115).
- Earlier rules kept, unchanged code: Allow only for printable ASCII input, no Allow for a cut input, Deny works, signatures per request, tap-only Answer, old-path jobs unchanged (all their tests pass).
- Gates on lane 1: xcodegen ok; check-public clean; Kessik Home 703 tests, 2 skipped, 0 failures, exit 0 (137 s); Kessik build succeeded; git diff --check clean.
- Known cost: text selected and copied from the card holds dots, not spaces. Not verified: the card on screen (no screenshot); VoiceOver reads each dot as "middle dot".

## Fix round 4, 2026-12-16 (owner decision)

A fresh Deep (Fable 5.2) review confirmed B2 closed and found blocking B3 at c82c13a: the card's wrapping Text hyphenates inside a word, and the added "-" is the same glyph as a real one, so `git commit -m "Update documentation and representative examples for internationalization"` and the same with `representa-tive` drew byte-identical screens on iPhone 17 (xSmall to accessibility5). The round 3 test laid out with Core Text, not the card's view, so it never saw this. Fixed in eb9d7d3, per the coordinator's decision (reversible):
- B3: `PermissionRowsView` (QuestionCardView.swift) cuts the drawn input into rows by character count: the measured width divided by the widest advance of the card's monospaced font at the current Dynamic Type size (printable ASCII and the space mark), at least 1. Each row is one Text with `lineLimit(1)` and `fixedSize(horizontal: true, ...)`, in a sideways ScrollView, so a row cannot wrap, hyphenate or truncate; one that did not fit would scroll, not change. The rows joined are the drawn text.
- N1: the space mark is now "␣" (U+2423); a real one in an input draws as `<U+2423>` and gets no Allow.
- N2: the tool name gets the same rule: `QuestionCardSend.allowRefusal` refuses an Allow when the tool is not printable ASCII (checked again in `send`), and the card draws the tool in the same rows. AssistantModels.swift untouched (item 199).
- N3: "Read again" also clears the typed reply. Not covered by a test (view state).
- Tests render the card's own view (UIHostingController in a window, en_US locale, a locale that hyphenates):
  - testTheCardsRowsNeverDrawAHyphenOrLoseACharacter: the B3 pair and the B2 pair at 12 widths (200 to 420 pt) by 5 sizes (xSmall, large, xxxLarge, accessibility1, accessibility5): 120 of 120 pairs draw different images. For each input, the rows joined equal the drawn string, the rendered height is the row count times one row (no row became two lines), no sideways scroll has content wider than its bounds, and each row fits the width.
  - testAHyphenAddedOrACharacterRemovedNeverDrawsTheSame (the reviewer's quick probe): a hyphen added between two letters or one character removed, at 200 and 338 pt by xSmall, large and accessibility5: identical images 0 of 732.
  - testTheToolNameMustBePrintableASCIIForAnAllow: four tool names (Cyrillic letter, zero-width space, a real "␣", Hebrew letter): no Allow, no signature, no reply; Deny still signs.
- Mutant (the old wrapping Text, same font and selection): both render tests fail (264 failures); the probe gives identical images 11 of 732, and the B3 and B2 pairs draw alike at 11 of 120 pairs (every size from xSmall to accessibility5, 200 to 400 pt). Without the en_US locale the old Text did not hyphenate in the test host, so the locale is set in the test.
- Gates on lane 1: xcodegen ok; check-public clean; Kessik Home 706 tests, 2 skipped, 0 failures, exit 0 (290 s; the two render tests take about 80 s); Kessik build succeeded; git diff --check clean.
- Not verified: a full-screen screenshot of the card; VoiceOver reads the input as one label (with "open box" for each space mark). Text copied from the card holds "␣" for each space, and each row is selected on its own.

## Polish, 2026-12-16

The fresh Deep (Fable 5.2) review of round 4 (077bc9b) was non-blocking: B3 closed (0 of 40 identical full screens in en_US and de_DE; 0 of 1604 with the rows view; no overflow in 24 cases; replay 13/13). Branch row-196-final: main merged fast-forward, then row-196-fix3 merged with no conflict (git auto-merged AssistantModels.swift beside item 199's change). Polish in 3029ac4:
- N1: the rows' sideways scroll shows its indicator (`PermissionRowsView`). Test: testTheRowsShowTheSidewaysScrollIndicator.
- N2: the tool-name rule now has two layers. `Bridge.allowRefusal` (so `Bridge.mayAllow` and `Bridge.permissionPayload`) refuses an Allow for a tool name that is missing, empty or not printable ASCII (`Bridge.toolRefusal`); `QuestionCardSend.allowRefusal` keeps its own check as the first layer. Test: testANamelessOrNonASCIIToolGetsNoAllowAtEitherLayer checks the `Bridge` layer alone (`mayAllow` false, an Allow payload with a well-formed approval throws, a Deny payload builds) and the card's send (no signature, no reply, Deny signs).
- N3: an empty or missing tool name gives no Allow ("The request names no tool..."), in the same test.
- N4: the card's picks, typed reply and last result are one `QuestionCardDraft`; "Read again" (and the first read) calls `readAgain()`, which clears all of it. Test: testReadAgainClearsTheTypedReply.
- The `visibleInput` comment now says the function leaves an allowable input unchanged and the card draws each space as ␣ in its own rows.
- Mutants, each failing a test: the second layer removed alone (18 failures in the new test; the round 4 test still passes, as the first layer holds); both layers removed (64 failures in two tests); `readAgain` keeping the text (fails); indicators hidden (fails).
- Gates on lane 1: xcodegen ok; check-public clean; Kessik Home 722 tests, 2 skipped, 0 failures, exit 0 (190 s); Kessik build succeeded; git diff --check clean.
- Not verified: the Read again test covers the draft, not the view's button (the view calls only `draft.readAgain()` to reset).

Sign-off, 2026-12-16. Builder: Opus 5.5 medium (3ec5ea2; rounds 1 1b13794, 2 19c826b, 3 095f5e4, 4 eb9d7d3; polish 3029ac4). Deep review: Fable 5.2 high: blocking B1 at 109491f (bidi format characters); blocking B1b at e5ec87f (a right-to-left letter); blocking B2 at 9ab90cd (a space at a wrap point drew as nothing); fresh Fable 5.2 high review: blocking B3 at c82c13a (SwiftUI hyphenation drew a hyphen not in the input); non-blocking at 077bc9b. Rounds 3 and 4 by the owner's decision of 2026-12-16 to resolve the display ambiguity. Coordinator decisions (reversible): Allow only for a printable ASCII input and tool name; every space drawn as ␣; the card draws its own rows. test-weakening.py: one new fixture-writer skip, reviewed. Owner to decide: fresh Face ID for sensitive approvals (item 197). Owed: VoiceOver, a physical device, live answers through the installed bridge.
