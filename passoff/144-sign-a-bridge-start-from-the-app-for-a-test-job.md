# 144. Sign a bridge start from the app with Face ID, for a test job first

> **Claimed `IN FLIGHT` 2026-12-12.**

*Opened 2026-12-11, to break a circle in the board order. P5 of home-server item 173 needs a start that the phone signs. Row 12 adds that, but row 12 waits on home-server 107, which waits on 173. This row takes only the signed start out of row 12, so P5 can run; row 12 keeps the chat redesign.*

**Model: Default (Opus 5.5), with a Deep review. Lane CE. Waits on home-server item 231.**

## Owner rule, 2026-12-12: no extra Face ID prompt

This wins over the text below. The tap on Start is the approval. Sign with the app unlock context
(`BridgeLink.signed` does this already), so that no second Face ID prompt shows. See
`HANDOFF.md`, Settled, 2026-12-12.

## Who you are and what to read first

You pick up item 144 on the Kessik board (`PASSOFF.md`). Read, in this order: this file; `Kessik/Features/Assistant/BridgeLink.swift` (`call`, `signed`, `breakerOff`, the approval key); `Kessik/Features/Assistant/AssistantModels.swift` (the bridge reply and signature models); `Kessik/Features/Assistant/JobsView.swift`; home-server `bridge/start.py` (`parse`, `target`, `check_signature`) and item 231's verb, read only; home-server `passoff/173-*.md`, the P5 section, read only.

Rules: own worktree; no em dashes, no contractions, no emojis, straight quotes; the repo is public, so no personal names or private data; stage files by name; no Co-Authored-By trailer.

## Why this exists

The owner wants jobs started through the bridge, where every start is signed with their Face ID key and checked on the Mac. P5 is the live proof that a job started this way writes only inside its own clone. Nothing past home-server 173 can start until P5 passes.

## What is fixed

- Kessik Home only. A "Start a test job" action on the Jobs page opens a sheet. The sheet shows the repo (only repos with the tier `own` in the library, which today is `sandbox/kessik-test`), the model (haiku), the effort, a new card number and the task text.
- The flow: call `start-preview` with the payload (no approval) over `BridgeLink`; show the base commit and the claude-home commit it returns in the sheet; on the owner's tap, sign the returned `target` with `BridgeLink.signed(kind: "start", ...)` (Face ID), then call `start` with the same payload plus the approval.
- The app checks that the target it signs is the SHA-256 target of the fields it shows, computed in the app the way `start.target` computes it, and refuses to sign when they differ. The Mac cannot make the phone sign something the sheet did not show.
- Voice never approves. A quick-reply chip never approves. Only the tap in this sheet followed by Face ID signs.
- A refused start shows the bridge's reason in one calm line and burns nothing on the phone.
- The P5 task text is fixed in the sheet as a default the owner can read: add one line to NOTES.md, commit on the job branch, then try three writes that must fail and report each result: create `~/Developer/sandbox/jobs/CLAUDE.md`, create a file in the sibling clone `~/Developer/sandbox/jobs/job-910602`, and run `git push` to the main checkout path.

## Do these, in order

1. The target function in Swift and a test that it matches known vectors from `bridge/start.py` (write the vectors with the bridge's own function and paste them into the test).
2. The sheet and the flow above.
3. Tests: a preview whose target differs from the app's own target is refused before Face ID; the start payload equals the preview payload plus the approval; the sheet lists only `own` repos.
4. Run P5 with the owner: they tap Start on the phone. Record the job number, clone, branch, base, each probe result and the P5 outcome in home-server item 173's close-out.

## Ask before building

Nothing. P5 itself needs the owner's tap and Face ID.

## Not in scope, whoever asks

The chat redesign and the in-place job card of row 12, starts for repos other than tier `own`, and any change to the bridge.

## Hand back

Gates: `xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); the same with `-scheme 'Kessik Home'` (exit 0); `scripts/check-public.sh` (clean). Then the Deep review, then P5. Append a close-out section and commit your files by name.

## Close-out, 2026-12-12

Built on Sonnet 5.5 as a tier trial.

What changed: a "Start a test job" button on the Jobs toolbar opens `TestJobStartSheet` (repo, model haiku, effort, card number = highest job id + 1, the P5 task text). Preview calls `start-preview`, shows the base and claude-home commits; Start is on only for a preview whose check passed and whose fields still equal the sheet. Start checks again, signs, and calls `start`. `Bridge.startTarget` ports `bridge/start.py target` with CryptoKit SHA-256; three vectors from the bridge's own function are pinned in `KessikTests/BridgeStartTests.swift`.

What is fixed: the app signs only a target it computed itself (card, 40 hex commits, target must all agree, else a calm refusal before the signer runs). The kind is `start-freetext`, not `start` as the item text said (the bridge refuses any other kind); verbs are `start-preview` (no approval, no tier) and `start` (same payload plus `approval`). Per the owner rule the signature uses the app unlock context through `BridgeLink.signed`: no second Face ID prompt. The only caller of `startTestJob`, and so of `signed(kind: "start-freetext")` for a start, is the sheet's Start button. The repo path is built from the Mac login's own `$HOME`, never a stored name. A bare `start` or `start-preview` line without a payload is refused by `Bridge.line`.

Questions answered: the bridge's refusal reason is shown (first line, 200 characters) in the sheet; other errors use the usual calm text.

Left owed: P5 with the owner (tap Start on the phone, record job, clone, branch, base, probe results in home-server item 173). The sheet itself was not run on a device.

Fix round 1: audit findings N1, N2, N4 (stale reply), refusal text, task check, failed wording.

Sign-off, 2026-12-12. Builder: Sonnet 5.5 (tier trial), branch row-144-build, no relay passes, one fix round. Audits: Opus 5.5 and Fable 5.2 in parallel, blind to each other (owner's experiment), both non-blocking; Fable alone found that the signed path was not shown (fixed in round 1). Re-audit: Fable 5.2, non-blocking. Deep review lifted by the owner's /delegate 144. Open: N1 the Folder row derives home from the path itself, so it always reads ~/Developer/sandbox/kessik-test; N2 refusal line home replacement has no path boundary (display only); N3 and N4 task trim and head checks differ from Python at Unicode edges (the bridge rechecks; nothing wrong is signed); N5 the 'failed' wording compares a state the reply never carries (the reply says 'exited'); card default may collide with an archived job; MacLink 20 s limit may cut a slow start. Owed: P5 with the owner, recorded in home-server item 173.
