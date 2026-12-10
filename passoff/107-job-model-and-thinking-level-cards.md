# 107. Job model and thinking level cards, before and during a run

*Opened 2026-12-10, from the scope of item 103 and the owner's answers of the same day.*

**Model: Default (Opus 5.5). Lane BA. Waits on 106, /Users/zachshort/Developer/home-server/passoff/README.md item 201, /Users/zachshort/Developer/home-server/passoff/README.md item 202, 102.**

## Who you are and what to read first

You are the builder of item 107 on the Kessik board. Read `docs/design/agent-places-and-settings-2026-12-10.md` in full, including "Answers, 2026-12-10" at its end. It is the design; this file names your part.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius.
- No model ever approves a permission prompt. Every change the agent proposes needs the owner's tap. Class `deny` entries are never actionable.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

The owner wants the agent to reach every part of the app and propose a card for it ("turn on dark mode", "show me archived chats", "show me where the help section is", "change x task to opus", "change x task's thinking mode"), with no hand-kept list on the agent side: each feature describes itself once, where it is defined.

## What is fixed and what to do



## Files it owns

Row K-C in section 8 with answers 3 and 4: a card that sets a proposed job's model tier and thinking level (every job has an explicit level; the agent proposes one with its reason, medium when it gives none), the level in the signed job start, and for a running job a card that calls home-server item 202's live change verb after the owner's tap. The value always comes from the allowed list; the card never offers free text.

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Take simulator screenshots of each new card and name them in the close-out. Append a `## Close-out, <date>` section to this file.
