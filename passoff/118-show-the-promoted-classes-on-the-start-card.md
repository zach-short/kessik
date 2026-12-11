# 118. Show the promoted classes on the start card that the owner signs

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Deep (Fable 5.2); Deep review. Lane BL. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 208, 12.**

## Who you are and what to read first

You are the builder of item 118 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-G of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Deep (Fable 5.2); Deep review. Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, section 11 ("What the owner signs at start") and section 10.4 (limits checked at call time).
3. Item 12 and its close-out (the start card and the signed start target); home-server item 208 and its close-out (the class set with epochs in the start target), read only.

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

Home-server item 208 adds to the signed start target a hash of the promoted classes, with their epochs, that the job will be decided under. Kessik builds the same target. If the start card does not show those classes in plain words, the owner signs a hash of something the card never showed. That mismatch is silent, which is why this row is Deep.

## What is fixed

Read these before changing anything; do not reopen them.

- The start card lists each promoted class the job will run under, in plain words (the same literal power line as the promotion card of item 116), with its epoch.
- Kessik builds the class set hash from the shown values only, and signs only that. A bridge value Kessik cannot show turns the start into an error, not a silent sign.
- An empty class set shows "No learned permissions apply to this job."
- A class promoted after the start never applies to that job; the card does not need to say more than the set it signs.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Confirm item 12 and home-server item 208 are DONE. If not, stop. If the board prefers to fold this row into item 12, stop and say so.
3. Read the start target format from home-server item 208's close-out.
4. Add the class lines to the start card and the class set hash to the target Kessik builds.
5. Tests: a target vector that the bridge self-test also checks; an empty set; a set the card cannot draw is refused.

## Ask before building

None.

## Not in scope, whoever asks

- The hook decision (home-server item 208).
- Any home-server file.

## Files it owns

Kessik/Features/Assistant/HandoffCardView.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/BridgeTests.swift

These are where item 12 is planned to put the start card and the start target. If item 12's close-out puts them elsewhere, stop and report before you edit another file.

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

An independent Deep (Fable 5.2) reviewer reads the diff in its own worktree, read only, before the item closes, and tries to make the card show less than the target binds. Fix its findings or record in the close-out why one stands.

What the owner should see: A start card names any learned permissions the job will run under before the owner signs.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.
