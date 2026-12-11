# 115. Add the Autonomy page: state, agreement, activity, ledger health and Undo per project and class

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Default (Opus 5.5). Lane BI. Waits on /Users/zachshort/Developer/home-server/passoff/README.md item 205, /Users/zachshort/Developer/home-server/passoff/README.md item 206, /Users/zachshort/Developer/home-server/passoff/README.md item 143.**

## Who you are and what to read first

You are the builder of item 115 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-C of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Default (Opus 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, sections 10 (all), 12.4 (the page and Undo) and 2.3 (the evidence rule).
3. `docs/design/answer-jobs-from-chat-review-3-2026-12-10.md`, findings M1 and M2 (what the epoch warnings mean).
4. Home-server items 205 and 206 and their close-outs (the `ledger` and `autonomy` read verbs), read only.
5. `Kessik/Features/Assistant/BridgeLink.swift` and `Kessik/Features/Assistant/AssistantModels.swift`.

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

Every autonomous act must be visible and undoable. The owner sees here what the agent has learned per project, what it did alone, and turns any class off with one tap.

## What is fixed

Read these before changing anything; do not reopen them.

- Per project: classes with state (off, shadow, on, frozen), the agreement line (for example "31 of 31 over 9 days and 10 jobs, lower bound 0.89"), the reason for the last change, the stakes and the tier with a flag when either changed, and a switch that only turns a class off. Off needs no signature; on is the promotion card (item 116).
- Activity: every act by `class` or `autonomy` actors, newest first, from the ledger's `decisions` and `uses` rows: time, project, job, class, what was done, the evidence line, and Undo where one exists (scope 12.4 table). A store submission says its Undo is partial; a push is never autonomous.
- Shadow: the last predictions and whether they matched.
- Ledger health: Kessik keeps the highest epoch and the epoch file id it saw per class and warns when the bridge reports a lower epoch or a different file id (review 3, M1), and when the chain head does not descend from the last one seen. A demotion with the reason "epoch raised outside the bridge" (M2) is shown as such.
- Pause all is the breaker's on switch (exists, `bridge/cli.py:83-84`).
- Card labels and values come from bridge data, never from model text. Project names come from the bridge; the page never shows the stakes list itself beyond each project's own value.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Confirm home-server items 205 and 206 are DONE, and read their verbs' output shape. If not, stop.
3. Add the read calls and models to `BridgeLink.swift` and `AssistantModels.swift`.
4. Build `AutonomyView.swift`, reached from the drawer and from every "Done for you" line.
5. The class off switch (no Face ID) and the Undo actions (revert through home-server item 143's verb).
6. The epoch and chain warnings, with the last seen values kept on the phone.
7. Tests in `AutonomyTests.swift`: decoding, a lower epoch warns, a changed file id warns, off needs no signature.

## Ask before building

None.

## Not in scope, whoever asks

- Turning a class on (item 116).
- Any home-server file.
- The never list and the protected list (home-server item 207).

## Files it owns

Kessik/Features/Assistant/AutonomyView.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/AutonomyTests.swift, project.yml

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

What the owner should see: The Autonomy page lists each project's classes, what the agent did alone, and a warning if a counter went down.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.
