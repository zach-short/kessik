# 116. Promote, hold and demote a class on the proposal card, with Face ID over the bound target

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Deep (Fable 5.2); Deep review. Lane BJ. Waits on 35, /Users/zachshort/Developer/home-server/passoff/README.md item 206.**

## Who you are and what to read first

You are the builder of item 116 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-D of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Deep (Fable 5.2); Deep review. Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, sections 2.3, 10.2, 10.4 (the gate, the card and the promotion signature) and the "Promotion forgery" row of section 15.
3. Item 35 (the proposal card) and its close-out; home-server item 206 and its close-out (the promotion target), read only.
4. `Kessik/Features/Assistant/ProposalCardView.swift`, `Kessik/Features/Assistant/BridgeLink.swift` (`ApprovalKey`).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes.
- Public repository: no personal names and no private data. Say "the owner".
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- No sudo. Never type a password. A step that needs root is a command the owner runs; print it, do not run it.
- Email, calendar, messages, facts and uploaded files stay on the mini and go only to local models.
- Money never becomes autonomous. Passwords and sudo go only through the narrow paths (owner answer Q-A): named root commands through the root broker, a password manager hand-off the owner approves per item on the phone, scoped tokens per service. No general password or sudo power.
- Stakes: the paid projects are listed in the "Stakes" section of `~/Developer/zach-short/library/projects.md`; every other project is a passion project, and a project not on the list counts as paid. Do not copy project names from that list into a public file.
- Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

A class becomes autonomous only when the owner signs its promotion with Face ID. The card is the only thing the owner reads before that signature, so it must show exactly the power the signature grants. A card that shows less than the target binds is a silent failure, which is why this row is Deep.

## What is fixed

Read these before changing anything; do not reopen them.

- Kind `promote`, level 3 or higher (level 4 for grade R3). Face ID, the biometric key only.
- The target is a hash over: the project's root commit hash and folder id, the class, the grade; the hash of the code rule table for the class; the tier and the stakes at that moment; the evidence set hash (the exact counted request ids, answers and input hashes); the current epoch of the class and the epoch file id (review 3, M1). Kessik recomputes this hash itself from the values the card shows, and signs only that hash. If the bridge's hash differs, the card shows an error and offers no Accept.
- The card states the literal power in plain words (for example "Jobs in this project will run `xcodebuild test` with any arguments inside their clone, with no question. Tests are code the job wrote."), shows distinct sample commands from the evidence, the counted cases, the agreement line, the tier and the stakes, and flags a tier or stakes value that changed since the first counted case, with the library commit that changed it. A Bash class card says that sandboxed Bash can read most of the home folder.
- Hold and demotion are shown, with their reason. A demoted class needs the full gate again and a new signature.
- Card text comes from bridge data, never from model text. Never a chip, never voice.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Confirm item 35 and home-server item 206 are DONE. If not, stop.
3. Decode the promotion proposal and build the target hash in Kessik from the shown values.
4. Draw the card: literal power, samples, cases, tier and stakes with change flags.
5. Accept signs with Face ID over the recomputed target; a mismatch shows an error and no Accept.
6. Tests: the target hash matches a vector the bridge self-test also checks; a changed stakes value changes the hash; a mismatch disables Accept.

## Ask before building

None.

## Not in scope, whoever asks

- The gate math (home-server item 206).
- Turning a class off (item 115).
- Any home-server file.

## Files it owns

Kessik/Features/Assistant/ProposalCardView.swift, Kessik/Features/Assistant/BridgeLink.swift, KessikTests/PromotionCardTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

An independent Deep (Fable 5.2) reviewer reads the diff in its own worktree, read only, before the item closes, and tries to make the card show less than the target binds. Fix its findings or record in the close-out why one stands.

What the owner should see: A promotion card reads like the power it grants, and Accept asks for Face ID.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.
