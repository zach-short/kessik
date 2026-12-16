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
