# 117. Offer a reply draft above the composer for a plain question

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Mechanical (Sonnet 5.5). Lane BK. Waits on 13, /Users/zachshort/Developer/home-server/passoff/README.md item 210.**

## Who you are and what to read first

You are the builder of item 117 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-E of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Mechanical (Sonnet 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, sections 6 and 7 and the 4c row of section 15.
3. Item 13 and its close-out; home-server item 210 and its close-out (the draft verb), read only.
4. `Kessik/Features/Assistant/QuestionCardView.swift`, `Kessik/Features/Assistant/AssistantModels.swift`.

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

The owner may want help wording a reply to a job. The draft comes from the clean-room writer, which sees no facts, mail or history, and the owner adopts it by sending. The job still gets only text the owner chose to send.

## What is fixed

Read these before changing anything; do not reopen them.

- The draft shows above the composer, never in it. A tap copies it into the composer, where the owner can edit it. The Send button sends whatever is in the composer.
- Drafts only in untainted topics. In a topic tainted by mail, calendar, a shared file or job output: no draft, no suggestion chip that holds an answer.
- A draft is never sent by a timer, by voice or by a chip. A drafted reply never counts as evidence for any class.
- Kessik tells the bridge whether the sent text was "drafted, edited" or "drafted, sent as is", through the field home-server item 210 defines.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Confirm item 13 and home-server item 210 are DONE. If not, stop.
3. Ask for a draft only when the topic is untainted and the job waits on a plain question.
4. Show it above the composer with a copy tap.
5. Send the drafted flag with the reply.
6. Tests: no draft in a tainted topic; the copy tap fills the composer and sends nothing.

## Ask before building

None.

## Not in scope, whoever asks

- The writer itself (home-server item 210).
- Choices and permission prompts: no drafts.
- Any home-server file.

## Files it owns

Kessik/Features/Assistant/QuestionCardView.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/ReplyDraftTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

What the owner should see: A plain question in an untainted chat shows a suggested reply above the composer; nothing is sent until the owner taps Send.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.
