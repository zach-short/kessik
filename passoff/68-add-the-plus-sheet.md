# 68. Add the plus sheet

*Opened 2026-12-10, from design row D15 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane X. Waits on 59, /Users/zachshort/Developer/home-server/passoff/README.md item 180, 19.**

## Who you are and what to read first

You are the builder of item 68 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.8 (the + sheet), section 6 (privacy notes), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. The close-outs of items 59 (`PillComposer`), 180 (the upload verb) and row 19 (the calm composer and `ReplyChips`).
4. `Kessik/Components/SheetScaffold.swift`, `Kessik/Features/Assistant/JobStart.swift` (start a job today), and `Kessik/Features/Settings/ThemeImport.swift` (a file picker already in the app).
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

The composer's + opens an "Add to chat" sheet: photos, camera, files, and Kessik's own rows (start a job, new terminal session, recipes, skills). Files go to the mini over SSH, never to a cloud, and they taint the topic so a sender or a file can never start work.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.8: a `SheetScaffold` with close at the left. 1) A photo strip (the system limited-library picker), Camera, Add files. 2) Kessik's own rows, each with a chevron: Start a job (repo pick, then the message Zach types; it goes through the clean-room writer as today), New terminal session (Mac and folder pick), Recipes (library `job-recipes.json`, as reference cards), Skills (the skills in claude-home, which start a job that runs that skill).
- Answer (owner's call 3): yes. Photos and files go to the mini, kept 30 days in a 0700 folder of the agent user, read only by the local model, and the topic is tainted (`shared_item`). The upload verb is item 180. Whether the local primary model can read images is not verified: if it cannot, the row sends text files only and photos show as "Saved on the mini". Read what item 180 found and follow it.
- An upload is capped in size and kind by the verb. The phone also checks the cap and shows a calm line, not an error code. Never send an upload anywhere except the verb.
- A topic that holds an upload is tainted: the chat shows no job proposal from it. Kessik shows what the server says; it holds no taint logic of its own.
- Camera needs a camera usage string in `project.yml`. Add it. If the Recipes or Skills row has no verb to read its list (rows 33 and 34 and the library are the sources), hide that row. Do not show a row that does nothing, and do not invent a verb; record the need in the close-out.
- The composer's + button comes from `PillComposer` (item 59). This item passes the handler and opens the sheet. The photo strip and Camera belong to the system pickers, so Kessik needs no photo library permission string beyond the camera one.
- Home-only code: everything under `Kessik/Features/Assistant` is left out of the public build by `project.yml`. A new test file that uses Assistant code goes in two lists of `project.yml`: the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests`.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/AddSheet.swift`
- `Kessik/Components/PillComposer.swift`
- `project.yml`

`PillComposer.swift` is also named by items 59 and 69, in that order. `project.yml` is shared with rows 22, 40, 46 and items 59 to 76 that name it; they never run at the same time. `project.yml` is here only for the camera usage string.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the close-outs and the verb of item 180: its name, arguments, size and kind caps, and what it says about images.
3. Build `AddSheet`: the photo strip, Camera, Add files, and the four Kessik rows, each opening its existing flow. Use `SheetScaffold`.
4. Upload a chosen photo or file over the existing SSH link through the verb, with progress and a calm failure line. Show "Saved on the mini" for a photo that the local model cannot read.
5. Add the camera usage string to `project.yml`, with a plain sentence that says what the camera is for.
6. Connect the composer's + to open the sheet, through the closure of `PillComposer`.
7. Test with a fixture file: it is sent through the verb with its name and kind, it is refused over the cap, and the sheet never calls any other verb for an upload. Take screenshots of the sheet at the default size and AX5.

## Ask before building

Nothing. Answer 3 settled photos and files. If item 180 found that the local model cannot read images, follow its fallback and say so in the close-out.

## Not in scope, whoever asks

- The upload verb and the taint rule on the mini (item 180).
- Dictation (item 69) and voice mode (item 70).
- Sending any file to a cloud model, a job or Telegram.
- A "Plugins" row: there is no connector marketplace (design section 4).

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots; an upload test with a fixture file.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.

## Added from the reference observation, 2026-12-10

Source: `docs/design/reference-observation-2026-12-10.md`, sections 3.1 and 4.

- Skills in plain words (the owner's "do better" item): the Skills row lists one plain line per skill (its name and one short sentence, at most 60 characters), with the full text behind a tap. If a skill has no short sentence, show its name only.
- An explainer before the camera prompt (the owner's "do better" item): before the first `AVCaptureDevice.requestAccess`, a short sheet with a `camera` icon, one sentence ("Photos you take here go to your Mac mini only, and the local model there reads them."), "Continue" and "Not now".
- No silent failure on an upload: the item shows in the composer with a progress ring, then a check; on failure a line "Could not send the file. Tap to try again." and `.sensoryFeedback(.error, trigger:)`.
- The send button in `PillComposer` reads `\.channelAccent` (item 63's `ChannelPalette.swift`) for its fill and the luminance rule for its glyph, falling back to `Theme.accent`. **Owner's call A** (design section 7) decides this; the recommendation is yes. If it is not answered, leave the send button as it is.
- Kessik Home is chat-first (design section 1): in Kessik Home the "New terminal session" row moves out of the plus sheet into the Sessions sheet, which is one level down in the drawer (item 95).
