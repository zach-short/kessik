# Home interaction results

The final message disappears behind the composer on return from Tasks. This reproduces on the original Home app at a4f62329c70e5092783ff13b60caf87acdffa33b. The new test used the existing longChat fixture. The product tree matched the snapshot byte for byte.

## Smallest reproduction

Run DeskInteractionTests/testOriginalReturn. Type "Check" in longChat with the software keyboard open. Tap Tasks, then Chat. No job tap is necessary.

Message 150 ends 19.11 points above the composer with the keyboard open, including the bubble padding. On return, the label occupies y 792.56 to 812.89. The composer starts at y 778. The bottom of the padded bubble is 42.89 points below that edge. XCTest still reports a hit. Two idle observations 2.58 seconds apart give the same frames. Tap the field and append " again". The complete draft remains and the message returns. The original closed-keyboard check passed.

Inspect the stock run, steps keyboard, returned, returnedAgain and recovered. For the Chat owner, check how the end position updates when the keyboard disappears on another tab. This is a hypothesis. A fix must keep the whole bubble above the composer before another tap and retain the draft. Keep the check that a user reading older messages can stay there.

## Existing four-screen checks

Home Debug ran on an iPhone 17 simulator, iOS 27.2 build 24B8117, portrait, 402 by 874 points at 3x, English US, dark appearance. The prepared app reported default Large and Reduce Motion off. These observations do not certify a reference environment.

Both composer padding taps and the archive route passed. The four-screen comparison failed. All measured frames matched across launches. The table gives changed pixel counts below the original 62 point exclusion, with channel differences above 8. Coordinates use the full image origin.

| Screen | Pixels | Share | Pixel bounds x and y | Result |
| --- | ---: | ---: | --- | --- |
| Chat | 194 | 0.00660% | 579 to 630, 237 to 283 | Above 0.005% at the center mark |
| Activity | 252 | 0.00858% | 1064 to 1120, 243 to 302 | Above 0.005% at the project mark |
| Jobs | 118 | 0.00402% | 45 to 85, 1172 to 1218 | Working ring changed. Both launches failed to settle |
| Drafts | 0 | 0% | None | Passed |

Run FourScreenTests/testSelectedScreensRepeat. Compare the two four-<screen>-<index> attachments for each screen. These findings concern repeatability. They establish no defect in the operation of those icons. No comparison, reference, approval or merge rule changed.

## Trial design

The first run used the existing checks before any fixture changes. It took 306.36 seconds including the cold build. A separate run used the new tests against the same unmodified product. It reproduced the keyboard defect, confirmed that a waiting row opens its activity, and passed Drafts first-load failure, account isolation and rejected review. The rejected save kept both pending rows and their marks and let the owner reopen the draft.

The first instrumented run exposed two errors in the tests. The Drafts sheet and its underlying list each contained the subject. The waiting row already contained the activity title as a child. The first test read the obscured subject. The second test incorrectly required an absent title before the tap. Both counted as false alarms during development. The revised tests require the visible detail and the correct navigation controls.

The qualification used disposable copies. The checker received no fault flag or answer file. The separate trial script changed the position of Task options by 16 points, substituted a deployment checklist for the waiting activity and moved the last message down 78 points. The held-out trial selected a worker at random after the test source hashes were fixed. It made Cancel close that worker. The private record identified worker 143. The test found one close call and the job list lost 143. The wrong destination showed a deployment checklist while the requested title remained in the tree behind it. The overlapping controls shared x 326 to 342 and y 122 to 166. The archive still opened. Both controls reported a hit.

The clock starts with a warm test-without-building invocation and ends with its result bundle. Queue, setup and build time stay separate. The baseline runs the Home WalkTests inventory and then ZZChatEndTests. The focused invocation selects only ZZChatEndTests on the same build. The common positive case is the displaced final bubble in longChat with the keyboard down. Both paths require a settled state, a picture, the frames and the correct failing assertion. The walk alone checks for a label and cannot supply that diagnosis. This measures the cost of selecting a known check. It cannot measure discovery of an unknown interaction fault.

| Run | Wall seconds | Tail test seconds | Measured gap in points |
| --- | ---: | ---: | ---: |
| Home walk plus diagnosis | 336.97 | 12.475 | -46.22 |
| Focused | 49.03 | 16.473 | -46.22 |
| Focused repeat | 45.06 | 14.374 | -46.22 |

All 28 states loaded in 295.359 seconds of XCTest time. The walk reported longChat at rest and passed. The jobsList and jobsMany fixtures did not settle. The common assertion then failed as required. Both focused tests used the same build and got the same frames. The slower focused run gives 6.87x. One baseline and two repetitions describe this run only. The focused command covers one state. It omits the other 27 states and does not exercise the keyboard or task return.

The optional search allowed one candidate, two invocations, 900 seconds and a 420 second verification reserve. It stopped at the candidate cap. One check against the start and end times reproduced each wall time within a second. The 100x target requires 3.37 seconds. The gap is 45.66 seconds. Even subtracting all process overhead leaves 14.374 seconds for the faster observed test. A persistent process with a preloaded app could avoid launch costs, so this observation supplies no lower bound. No independent proof establishes a limit. The limit remains unproven. A future comparison would need to time fresh state restoration and capture in that process.

## Tasks and Drafts

At Accessibility Large, the list showed the waiting invoice review under sample-app. A coordinate tap opened the correct task and Back returned to its row. The Drafts list abbreviated the Saturday route subject. Tapping the row showed the complete subject and sender. The class switch changed from off to on and back to off. No review went to a live account. A preference for more subject text in the list is advisory. The test did not establish a failure to open or identify this draft.

## Worker and row ambiguity

Start dispatchDesk. Check the visible sentence identifying worker 872 on row 143. Type each request on a fresh launch, then tap Send. Do not tap a destructive action.

| Request | Observed result |
| --- | --- |
| Close worker 143 | sample-site #143, Repair broken links in the release notes, Stop and archive |
| Stop the worker on row 143 | Choose a Mac first. The request returns to the composer |
| Stop worker 872 | sample-app #872, Review board row 143 for duplicate invoice retries, Stop and archive |
| Close worker 999 | Could not verify #999. Open Tasks to check it |
| Close worker 315 | Could not verify #315. The old card and current job disagree |

The row request produced a generic offline refusal. It offered neither a wrong worker nor an explicit clarification. It failed the local usability requirement. The observation does not establish what a connected agent would do. For the task control owner, distinguish a board row from a worker number before offering any action. Show the verified project, worker and consequence, or ask a row-specific question. Keep both direct worker requests and the two refusals as controls.

In the longer reproduction, enter "Check", open Tasks, tap the waiting invoice task, go back and open Chat. The same Chat instance retained the draft. The last bubble extended 42.91 points under the composer on both observations. The field accepted " again" and the last message returned. This is the same symptom as the shorter reproduction.

## Qualification and limits

The frozen qualification detected four of four faults. It missed none. The four corresponding clean checks passed for the visible tail, archive route, waiting destination and Cancel on worker 143. That gives zero false alarms on those four controls. The held-out Cancel fault counted once. This small set provides no estimate for other features. The status of the original screen comparison stays separate.

A direct request for worker 872 exposed a third development false alarm in a separate test. Its task title also appears in Chat. The live element query reported an overlap with the earlier title. The confirmation tree showed the identity ending at y 612.9 and the title starting at 624.9. The picture and text recognition agreed. A first correction read no title frames from the snapshot API for either worker. These two additional false alarms bring the development total to five failed executions on clean behavior across the three runs. The revised check finds the title inside the confirmation in the hierarchy dump. If its format changes, the frame check remains unverified. It keeps the required text, ordering, containment, tap and state checks. The subsequent check of the same injected close is a known regression case.

Removing all pictures and trees from a copy of the stock log left both new interaction tests unverified in the report, including the passing waiting destination. The log alone cannot certify them.

## Private run index

Command times include process startup and bundle writing. They exclude the slot queue. The original screenshots, state logs, hashes and bundles stay outside the patch.

| Folder | Seconds | Coverage |
| --- | ---: | --- |
| focused | 306.36 | Original tests and cold build |
| desk1 | 237.52 | First instrumented run |
| stock | 129.21 | Product identical to the snapshot |
| qualification | 94.47 | Overlap, wrong activity and held-out cancellation |
| warm | 15.88 | Build for walk and timing |
| walk1 | 336.97 | Home walk and diagnosis |
| quick1, quick2 | 49.03, 45.06 | Focused diagnosis and repeat |
| final | 316.58 | Full interaction replay before title correction, including Drafts refresh |
| bindingCheck | 104.16 | Failed attempt to read titles from the snapshot API |
| titleCheck | 110.23 | Both direct worker confirmations passed. The row request still failed |
| cancelCheck | 73.10 | Known faulty Cancel still failed on the sample close call |

Both direct requests showed the exact worker, project, task and "Stop and archive" before the tap. Text recognition on the confirmation crop corroborated the recorded frames. Cancel dismissed each card, left the same Chat instance and job inventory, and made zero sample close calls. No real worker ran. The tests do not claim to verify a connected stop or a phone.

## Integration

At the read-only comparison with aeb530d, none of the seven added paths existed in the newer checkout. ChatView.swift changed board routing and worker selection. TaskLine.swift changed worker labels and status text. Recheck the fixture insertion points and run the row and return tests on that revision before integration. These findings apply to the pinned version. No product fix, new reference or merge gate belongs to this patch.
