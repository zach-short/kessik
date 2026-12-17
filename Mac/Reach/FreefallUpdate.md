# Reach on the Mini, December 16 update

Open [Reach.app](build/91503/Reach.app) and follow the [first trial](README.md). The [handoff](MiniHandoff.md) describes the controls and privacy boundaries. This build draws on [Freefall at 9f629e4](https://github.com/zach-short/freefall/tree/9f629e494186bab87a19731037c3d03981a15d91). It adds local preparation, selected text review, a tentative speech preview, source and destination feedback and an independent field check. No additional permissions were granted.

The executable SHA-256 is `c33d845529a2603d2ed623fb653cc751541d2b5fe225e87eb042c64a17ee5ab1`. The earlier build had SHA-256 `1775f7677a87c972e321f12ca8cf55f0d00076e09eb42c1650962710d85e7b6b`. Its bundle, source archive and baseline are in build/91503/freefall-before. The offline operator hash is unchanged. The December 16 optimization search remains closed. This was one requested update with a safety repair. There was no optional tuning, paid service or hosted inference in Reach.

## What changed in the wait

[Startup check](Checks/Mini/startup.py) allowed 1.2 seconds to read the same EADDRINUSE diagnosis before requesting the same short ChatGPT example. The prepared run started the local helper 120 ms into that interval. Every trial opened a fresh visible offline Chrome profile. The clock ended when the helper checked the guide, preview, focus, destination and two empty fields. The test excludes human input and placement.

| Build and mode | Click to checked preview, ms | Including reading interval, ms |
| --- | --- | --- |
| [Earlier build](build/91503/freefall-before/startup.log) | 1568.8, 1002.1 | 2773.8, 2207.1 |
| [Current, cold](build/91503/mini/update-startup.log) | 886.8, 888.2 | 2091.9, 2093.2 |
| [Current, prepared](build/91503/mini/update-startup.log) | 553.4, 643.0 | 1756.1, 1848.3 |

Both prepared runs had a shorter wait than the two cold runs of the same build. Two observations per condition cannot establish typical speed or a performance limit. Reading time overlaps some work. Chrome startup remains on the click path.

The [live panel check](build/91503/mini/update-live.log) supplied a question, test output, a draft request, a redirect and a shortening directly to the controller. From the first request it took 2.29 ms to request evidence, 3.16 ms to diagnose, 4.06 ms to prepare the corrected preview and 970.82 ms to verify the Chrome guide without a reading pause. Stop invalidated local work in 0.10 ms. The empty helper exited after 751 ms. Continue restored the preview without relaunching the helper. The [prepared panel check](build/91503/mini/final-advance.log) measured 505 ms from click to guide readback after a separate 1.2 second pause. It checked the proposed destination and that typing took back control.

## Verification

The [full suite](build/91503/mini/final-journey.log) passed both native runs with zero misses, 16 of 16 Mac and 16 of 16 operator questions, 13 of 13 public simulations, and the offline browser challenges. [Pending operation tests](build/91503/mini/update-pending.log) checked completion, Stop, typing and permission loss. The [guard checks](build/91503/mini/checked-guards.log) exercised restored edits, missing bindings, a revoked permit, Stop before entry, Escape during readback, a failed receipt and manual takeover. An interrupted write left its text available for inspection and reported uncertainty.

The [visible receipt check](build/91503/mini/update-receipts.log) used a public code and the packaged engine, the full example, a shortening, a click and direct inspection of both fields. EADDRINUSE to the Claude test field took 707.8 ms. ModuleNotFoundError to the ChatGPT test field took 639.0 ms. The click through receipt portions took 67.4 and 73.5 ms. Both fields passed exact readback in each case. A second review refused to overwrite the existing draft. These measurements start with Playwright ready. Neither case used a chat account.

The [earlier test](build/91503/mini/update-browser.log) checked for success immediately after a click. Both visible receipt trials still showed "checking" at that point. The [updated test](build/91503/mini/final-browser.log) waits up to four seconds for verification, then checks the same field values and occupied state. The immediate behavior is reproducible with `bash Checks/Mini/browser.sh --immediate`. The page also blocked a test wait that used dynamic evaluation. Checks/handoff.py now polls the same delayed callback condition directly. The page security policy, expected answers, independent evaluator and scoring rules were unchanged.

The independent source reviewer found three blockers. A canceled selection could still read a replacement, the test page could omit the two helper checks, and Stop could claim no write during a delayed receipt. The reviewer accepted the repairs for disposable evaluation after one recheck. Runtime tests are builder evidence. The [selection check](Checks/Mini/Advance.swift) used synthetic handles and a reader that fails if called after cancellation or a change of control. The speech check used text and a copy of the conversation. The [panel checks](build/91503/mini/update-run.log) exercised delayed authorization and interruption.

The signed app launched on the Mini. macOS reported it had finished launching, was active and was visible. A separate desktop inspection timed out. The panel check used the same Swift sources in a test executable. It verified visibility and hit testing, but the cold run initially lacked key focus. Click the text field if needed. An owner click through the packaged app, selected text in a real terminal or page, and live dictation remain open. The probe found no default audio input or Accessibility trust for its process. The app has no general language model, live documentation search or direct chat placement. The [earlier unfamiliar language result](MiniEvidence.md) and repeated destination hold still apply. No new transfer claim follows from these checks.

## Reproduce

Run from Mac/Reach on this Mini with disposable data. Copy prior results first because the scripts reuse file names. The visible checks bring Chrome forward. Keep the archived baseline and public-only operator directory in place.

~~~sh
wk run --slot xcode -- bash Checks/verify-journey.sh
python3 -IB Checks/pending-draft.py
wk run --slot xcode -- bash Checks/Mini/run.sh
wk run --slot xcode -- bash Checks/Mini/live.sh
wk run --slot xcode -- bash Checks/Mini/advance.sh
bash Checks/Mini/guards.sh
bash Checks/Mini/browser.sh
bash Checks/Mini/receipts.sh
python3 -IBu Checks/Mini/startup.py before
python3 -IBu Checks/Mini/startup.py
codesign --verify --strict build/91503/Reach.app
~~~
