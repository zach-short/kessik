# Reach on the Mini

Zach should be able to point out a problem once and keep thinking about it. The bar should recover the relevant evidence, show what it understood, act where Zach can see it and give control back immediately. [Meet Skydive](https://openai.com/index/meet-skydive/) sets the ambition for short feedback cycles, speech and typing in one session, visible progress and interruption. Its timing comparisons use other tasks. Reach has no matched result.

This is a local evaluation build. Try the [first-use walkthrough](README.md) with synthetic content. Read [the delivery evidence](MiniEvidence.md) before relying on a capability. Stop after Zach tries this build. [Claude continuation](ClaudeContinuation.md) is a separate brief for a future authorized iteration.

## Find the candidate

- Worktree: /Users/zachshort/.codex/worktrees/kessik-03-reach/kessik
- Branch: codex/kessik-03-reach
- App: /Users/zachshort/.codex/worktrees/kessik-03-reach/kessik/Mac/Reach/build/91503/Reach.app
- Recovered base: 7b29f20f93794fdc76d3c5acf2fedfaef03e9d4a. The previous Chrome product was b4356d903af0082872a92fabc6481e47586bb8ee. The prior session left Main.swift, UI/Desk.swift, README.md and build.sh changed and UI/Bar.swift and UI/Voice.swift new. The private mini-before directory holds their archive, the original app and prior logs beside the build.

Use the [current verification record](FreefallUpdate.md) for this build. The previous panel build, source archive and logs are in build/91503/freefall-before. The earlier [Mini evidence](MiniEvidence.md) records the original language limits and the closed performance budget. Zach authorized a local commit only. Run `git log -1 --format=%H -- FreefallUpdate.md` in Mac/Reach to identify the update.

## Changes for this trial

The [Freefall fork](https://github.com/zach-short/freefall/tree/9f629e494186bab87a19731037c3d03981a15d91) suggested preparing work during review, checking a specific control again and showing the intended target early. Reach uses its own implementation. No Freefall code or new runtime dependency was added.

UI/SelectedText.swift uses existing Accessibility access on demand. The first click reads the focused iTerm2 text area or Chrome static text. Use selection checks the process, window, title, control and range before requesting the text again. It compares the exact UTF-8 bytes. Stop cancels the child task. An AX call already in progress can finish. Later changes to an accepted snapshot do not update Reach. Identical text restored in the same control between observations can escape detection. There is no general tab identity guarantee.

UI/Voice.swift waits 160 ms after a transcript change. For a short request and small source it interprets a copy of the conversation. Revised speech discards the proposal. Return after dictation runs the current request from scratch. The bar shows the intended source and target during the browser check.

After a supported diagnosis stays visible for 120 ms, Reach can start one Python and Playwright helper. The helper gets no request data while waiting. It expires after 30 seconds, or earlier on a change or dismissal. Only the guide button supplies an allowed code, destination and length. Each click uses a fresh offline Chrome profile. Handoff/page.js tracks intervening changes to the evidence, preview and field identities. The helper independently checks all test field values before a confirmed write and reads them again before the page can report success. An interrupted write can leave text in place. Inspect the field if confirmation stops.

## How it works

The menu bar waveform and Dock reopen the top panel. Escape in the panel cancels active work and hides it. The panel keeps the native text field above one current result. A separate workspace still owns setup, notes, recordings, pins and the original test handoff. A large persistent activity view would cover the source Zach needs to see. The compact design gives up a permanent transcript. Hide and reopen keep a draft in memory. Closing the workspace clears its current result. Changing project sets discards their data.

Main.swift hosts one AppKit panel with SwiftUI content. UI/Desk.swift owns the conversation, source identities and pending work. It starts with an empty project. The screenshot from the recovered build showed Harbor sample data labeled as an iTerm2 result. Samples now require selection and carry a Sample label in the bar. Window snapshots show a window number. Click Use this snapshot only after inspecting it. Dropped text carries no verified app identity.

The request engine in Engine.swift and Question.swift uses local matching, a limited spelling correction, explicit choices and project-scoped notes. UI/RequestMemory.swift stores one interrupted lookup or draft intention. It can reapply destination, brevity and omissions against replacement evidence. It never restores placement consent. A wrong-window interruption requires a fresh source for the last referenced app. If a combined request used two sources, check both. A new source can leave the other snapshot unchanged. On a repeated destination decision the app stops and requires a fresh request. No persistent chat history or general planning model runs here.

UI/Diagnosis.swift connects six error identifiers to local summaries of [Node.js system errors](https://nodejs.org/api/errors.html#common-system-errors) and [Python exceptions](https://docs.python.org/3/library/exceptions.html). A code suggests a possible explanation. It cannot establish the actual configuration or prove a fix. A loaded Chrome source takes priority over this fallback. The bar can quote the selected text locally. Clicking Guide in Chrome gives a helper only the bundled topic, destination class and length preference. It reconstructs a synthetic example in an isolated profile. The editor deliberately differs from the local preview. Read it before placing it. No remote documentation search occurs.

UI/TestHandoff.swift launches the bundled helper with IP networking denied. It needs the existing Playwright environment under ~/Services/kessik-local/vision/env and Google Chrome. The helper checks the visible guide, generated example, destination and empty fields before returning a ready signal. The page separately requires a trusted click, checks identity and focus and reads back the fields. The bar reports the guide check. Only the page reports placement. Edits in that window do not synchronize back to the bar. Stop cannot retract a prior write. After a populated review, close that disposable window before starting another one. The public offline operator is a separate synthetic transport. No browser, Accessibility or microphone driver runs in that executable.

The earlier [transfer study](../Desktop/TRANSFER.md) found 14 successes in 20 new tasks. [The Apple study](../Desktop/APPLE.md) caught a plausible wrong-person edit. Those tasks and the local model differ from this build. A deterministic parser keeps screen contents local, avoids a model start and gives predictable boundaries for the six codes. Its language coverage is weak. The independent check in [the evidence](MiniEvidence.md) makes that cost visible. There is no measured basis for choosing a larger model or declaring a performance limit.

## Authority and first use

Use synthetic information only. No new permissions were granted. Typed questions, dropped output and offline Chrome need no microphone, Accessibility or desktop-wide recording access. For a single snapshot, keep a disposable iTerm2 or Chrome window in front and use the system picker. A changed focus can cancel the capture. OCR can miss text. The snapshot remains a past observation. A page or terminal line cannot authorize an action.

For dictation, connect an input device and select it under System Settings > Sound > Input. Click the mic. Allow Reach under Microphone and Speech Recognition if you choose. A system prompt can take focus. Click the microphone again after that happens. UI/Voice.swift requires on-device recognition. Stop and check the words before Return. Recognition does not submit a request. Text edits and loss of focus invalidate pending sessions. There is no always-listening stop command. Use Escape or the stop control for immediate interruption.

Optional window pins and external video require existing Accessibility access for Reach. Only grant it to this build if you intend to test those functions. The command-line check process has no such trust. Pins check the window and title before requesting a raise and distinguish an unverified focus change. They never identify a tab. External video also requires a system picker selection, one window and a matching focused title. It follows the whole selected window, including tab changes. Checks at intervals cannot prevent every intervening frame. Keep the entire window disposable. Saved videos remain under build/91503/Recordings. Use Record Reach to test the recorder without external content.

Keep approvals, the independent challenge, recorder and other assignments intact. No messages, account access, terminal commands on behalf of the product, publication, paid services or system permission changes were authorized. Manual transfer of notes or sample drafts remains under the user's control. The text filter is incomplete. Never treat a preview as safe to send.

## Next decision after Zach tests

First observe whether Zach can use the bar, choose the intended output and correct it without visiting the workspace. Check the actual microphone and picker on this machine. Verify focus loss, permission loss and late results with synthetic speech. Measure a matched manual path on the same content. The most consequential language test is whether a correction survives an ambiguous reselection while the old destination stays untouched. Require new independent review before lifting the destination hold. An actual chat integration would need a disposable target, a fresh explicit approval, stable conversation identity and independent readback that rejects an unchanged or wrong field. Keep it disabled until those conditions can be demonstrated.
