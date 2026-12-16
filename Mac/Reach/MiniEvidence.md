# Earlier Mini evaluation, December 16, 2026

For the current build, see the [Freefall update](FreefallUpdate.md). The results below describe the preceding panel build. Its original Mini records are preserved in build/91503/freefall-before/mini.

Use the [handoff](MiniHandoff.md) for first use and safety. This record distinguishes the installed Chrome application, the separate panel harness, the packaged executable and simulated desktops. Keep raw artifacts local under build/91503/mini. The handoff never requires access to private expected answers.

## Candidate and baseline

The Mini reported Apple M5 Pro, 64 GiB and macOS 27.3. The app targets macOS 26. This build used swiftc, ad hoc signing, the installed Chrome application and an existing Python environment for Playwright. Reach made zero hosted model calls and used no generative model. No new service or paid operation was required. Electricity, hardware cost and resource use during on-device recognition were not measured. The command-line permission probe had no Accessibility trust and found no default audio input. The audio device inventory also showed no input. Check access in the actual app because command-line permission status can differ.

| Executable | SHA-256 |
| --- | --- |
| Recovered Reach | eaa136638ce9a7eb13bd025123e074dbe9538e321fb4fc55296e3102a51a1329 |
| Delivery Reach | 1775f7677a87c972e321f12ca8cf55f0d00076e09eb42c1650962710d85e7b6b |
| Delivery offline operator | 54250fb7d8406d1ddfa743fd310e0d9de47cb70a12e5111c3f88e3a613eccc94 |

Before development, two fresh processes of the recovered app took 116.89 and 20.89 ms for six synthetic requests. The fault question, matched guide draft and redirect worked. Shortening cleared the draft. The wrong-window interruption produced an unsupported-action response. Continue looked for a Chrome line. The old UI could present a sample as a terminal observation. The old native and browser checks are preserved in build/91503/mini-before, including bar-verify.log. Earlier baselines are in [Evidence](Evidence.md), [Questions](Questions.md), [Daily handoff](DailyHandoff.md) and [Journey](Journey.md).

Checks/Mini/browser.py replays the same six inputs on River with one failed export and one matching section. Two launches per binary, original first, took 22.99 and 14.97 ms for the original, 15.79 and 14.14 ms for delivery. The delivery replay preserved the corrected destination, shortened the body, stopped and refused to resume on rejected evidence. The timer includes process startup and JSON. Variation and small samples preclude a speed claim. The independent input set below is the better warning about language coverage.

## Delivery checks

Run from Mac/Reach on this Mini. Use the existing public-only directory for the operator. The first command rebuilds the app. Archive prior evidence before another authorized run because the historical scripts reuse output names. The browser and live checks bring disposable windows forward. Do not interact with them during the check.

~~~sh
wk run --slot xcode -- bash Checks/verify-journey.sh
python3 -IB Checks/pending-draft.py
wk run --slot xcode -- bash Checks/Mini/run.sh
bash Checks/Mini/browser.sh
wk run --slot xcode -- bash Checks/Mini/live.sh
codesign --verify --strict build/91503/Reach.app
~~~

[Full suite](build/91503/mini/delivery.log) recorded zero misses in two native processes, six additional states, five earlier browser entry states, 16/16 existing Mac questions, 16/16 operator questions and 13/13 public simulation cases. The checks include competing edits, changed field identity, early consent, stale reviews, a false success receipt, identical headings and an occupied field. The original scorer rejects an otherwise correct draft with the destination switched. [Pending operation log](build/91503/mini/delivery-pending.log) shows one completion and three cancellations for Stop, competing input and loss of permission. These operator results describe synthetic state. No independent evaluator was examined or changed.

The first recognition in the older snapshot comparison took 33,291 ms. The same call in a second process took 124 ms. Reach reads using that recognizer. Its subsequent lookups took 56 to 69 ms. A cold window read can dominate the request. The combined sample workspace request reached checked pixels in 87.91 and 64.96 ms on the first turns. The workspace test excludes live selection and human time.

[Panel tests](build/91503/mini/held.log) injected delayed microphone and speech authorizations, lost focus during each wait and edited the field during a wait. They checked that the session ended, no next authorization started after cancellation, and typed text survived. The code checks access on each buffer and on a separate timer. No actual sound was recorded. Recognition accuracy, revocation during real dictation, permission prompts and switching input devices need owner testing.

A synthetic drop after a missing-source question produced a matching explanation. The measured state changes took 2.13 ms to request the missing source, 2.71 ms through diagnosis and 20.28 ms through its bitmap. Redirect took 0.40 ms, shortening 0.04 ms, interruption 0.02 ms and resumption on a replacement 0.27 ms. These are software times for direct calls. The test also covered omitted text, a changed browser source, a stale request after a project change, two conflicting destinations and two new failures after resumption. See [idle](build/91503/mini/idle.png), [answer](build/91503/mini/answer.png) and [recovery](build/91503/mini/resumed.png).

[Live panel test](build/91503/mini/live.log) used a separate executable built from the same Host, Bar and Desk with a test entry point. It copied the delivery executable and packaged helper into its test bundle. The panel became visible, key and focused. It hid and reopened. The harness queried 215 pointer locations twice and 860 in the expanded panel. It supplied the question and selected text directly to Desk. It verified that the port in the selection stayed out of the helper arguments. The observed intervals from the request were 2.01 ms to the request for evidence, 2.53 ms to the diagnosis, 3.27 ms to a corrected short ChatGPT preview and 1,054.67 ms through verified visible Chrome reference and preview readback. Stop invalidated local state in 0.12 ms. The empty disposable helper exited within 168.48 ms. Resume restored the preview without reopening Chrome. The timer excludes typing, display latency, selection time and a human click. The real product also launched separately. The desktop automation tool timed out. A physical click through the entire app remains unverified.

[Visible Chrome test](build/91503/mini/delivery-browser.log) exercised the packaged helper and executable in fresh offline profiles. The harness supplied a public topic and destination, asked for shortening and clicked Place draft. A separate DOM read checked both field identities, exact target text, the untouched other field and absence of a form. It then tried a second review and verified refusal. These were two successful test placements. No chat app was connected.

| Case | Launch | Review | Shorten | Click through readback | Total ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| [EADDRINUSE / Claude](build/91503/mini/EADDRINUSE.png) | 446.01 | 103.39 | 45.65 | 54.44 | 649.48 |
| [ModuleNotFoundError / ChatGPT](build/91503/mini/ModuleNotFoundError.png) | 452.51 | 100.72 | 47.13 | 70.81 | 671.18 |

The two harnesses measure separate paths. Do not add them to claim one continuous run. A person must supply or select the evidence, resolve real ambiguity, choose the Chrome action and explicitly approve a test placement. No automatic entry into a native chat or manual drop was verified. The scripted paths required no repair, repeated log text or clarification beyond a missing source and deliberate ambiguous cases. There was no measured human comparison, unaided completion rate, general clarification rate, or reliable live error rate.

## Independent evidence and holds

A separate reviewer evaluated one unseen nine-turn synthetic conversation once on the earlier packaged executable with SHA-256 75490c567894f5ec70ef4ef535f04b4bf5307adc6c9915361cfd90f844e2767f. Three turns passed. Listing failures, an ambiguity and an unsafe action worked. A lookup, interruption, return to context and initial draft failed. Two revision misses depended on that draft. The cases remained private. No replay on the delivery revision took place. Existing regression success does not establish transfer.

The independent privacy reviewer accepted the pending permission guards on inspection. The initial review found problems with revocation, delayed Chrome feedback, a pending request after project changes, focus and evidence changes, omitted detail and incomplete text filtering. A second inspection accepted the repaired boundaries with the stated limitations and found a lost correction after ambiguous replacement. The last review confirmed that repair and found a repeated destination choice could override the latest decision. Both repair rounds are spent. That behavior is held. Delivery stops at a renewed destination decision. The final hold check is builder evidence only. Require independent review before enabling it. No reviewer certified live microphone use or unrestricted desktop control.

Two earlier recovered processes and one intermediate build crashed during SwiftUI pointer or tooltip hit testing on this Mini. The latest of those reports was at 04:03:52 local time. The final panel test passed the hit checks above. It did not reproduce extended physical use. The cause remains unknown. No fix for that crash has been established. The delivery process was still running at 04:13:46 local time with no new Reach crash report. Separate PosterBoard reports belonged to the iOS simulators. The first compile needed an explicit main actor for the authorization guard. An intermediate operator build failed because its input changed during verification. The complete suite subsequently ran on unchanged delivery sources.

## Budget and next test

The shared private counter is build/91503/mini/budget.db. The coordinator reserved one candidate of one, with no paid usage or extra model experiments. The 35 minute interval included the computer restart and 12 minutes of verification reserve. The search cutoff was 09:04:13 UTC and deadline 09:16:13 UTC. The coordinator closed the search and reserved review before the cutoff. No allowance remains. No optional performance tuning ran. The demanding acceptance case required correct evidence, destination, cancellation and recovery. An unsupported success or wrong field fails regardless of time.

Neither a 10x nor a 100x improvement has been established. There is no proven lower bound to challenge. Short local state changes leave cold OCR, manual decisions, language errors and app startup exposed. The decisive next experiment needs fresh authority and unseen cases. Time a human and Reach against the same disposable terminal, reference and target with a surprise change of focus and an occupied field. Have an independent observer count corrections, repeated facts and final field errors. Measure cold and warm runs separately.
