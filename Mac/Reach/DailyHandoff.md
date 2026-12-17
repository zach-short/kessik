# Test handoff

## Fixed checks

The baseline is the disposable Chrome demonstration at 9bdb688. Keep the Example source, guide, request, Claude field and occupied ChatGPT field for both paths. Run two fresh private browser sessions each, three measured turns per session with fresh pages. Charge browser setup and teardown separately. Start a turn immediately before loading the local page. Measure until the checked preview is visible in the document, then until one click and an independent read of all field values. Include a check that the destination remains editable. Report actual timings including failures, without estimating human review or physical screen latency.

Require the exact project, failed check, matched heading, detail and question, the correct field and every other initial value. Change only the project of a correct draft in a negative control. Reject wrong destination, duplicate entry and entry after cancellation. Also check an occupied field, two projects with the same field label, duplicate identity, replaced element, changed source, a correction before confirmation, focus loss, competing input and Stop. Keep expected answers outside the app. Preserve the frozen application and operator checks.

This is a single product pass starting at 05:08 UTC on December 16. Keep the last eight active minutes for verification and handoff. No optional performance tuning or reopened searches.

## Try it

1. Open `build/91503/Reach.app`. With an empty request box and no recording in progress, click **Test handoff**.
2. Check the project, red failed line, highlighted guide, proposed text and destination. For a correction, type "the other project" and press Return. Then try "leave out line 2" and press Return. **Undo** restores the previous review.
3. Click **Place draft** once. Check the named editable field and the verification message. The existing Example / ChatGPT draft should still say "Keep this existing draft."
4. Close the test window to discard its contents. Before placement, **Stop**, Escape or leaving the window cancels the proposal. **Review again** prepares a fresh proposal. Stop does not erase a draft.

The shortest path from an open app takes one launch click and one confirmation. The earlier demonstration required a command with a request and one confirmation. Each optional correction takes a shortcut click or one phrase and Return. Neither test path requires copying, dragging, a permission change or a submit action. Other destinations in Reach still use manual transfer.

The app uses two bundled synthetic projects, Example and Orchard. Their check output and guides stay separate from your Reach projects, notes and recordings. The labels Claude and ChatGPT identify local text areas. Try "ChatGPT instead" on Example to check the occupied field. Switch to Orchard to continue with that destination. Corrections support project and destination names, the other project, removing the check or guide, Undo and Stop. The page blocks unsupported requests.

## Evidence from the app

The standalone executable starts the bundled helper. Each review uses the existing Reach engine through its JSON interface. The page shows the source, matching reference and proposed text. It binds confirmation to one review, project, label and field. It checks focus, document, source, preview and all initial field values again at confirmation. It then writes the text, reads back all four values and reports the verified destination. A failed check never triggers an automatic retry.

The standalone headless launch took 1.116 seconds including startup and cleanup in one run. Its returned review named Example / Claude, contained the three lines below and had placement enabled. All initial field values were unchanged. This launch check ends before confirmation.

## Evidence from the harness

The harness loaded the packaged helper in headless Chrome. It used Playwright to click the product button, read the project and destination of each field, compare all values and edit the resulting draft. The app supplied each proposal. The harness supplied the confirmation. It read this exact Example / Claude value.

~~~text
Example | FAIL  Export index
Export index - Compare row counts before archiving.
What should I check first, and how can I verify the fix?
~~~

After changing projects and omitting the guide, only Orchard / Claude received the following text. The harness also rejected two deliberately wrong result sets, one with the text in Example and one with text in both projects.

~~~text
Orchard | FAIL  Index refresh
What should I check first, and how can I verify the fix?
~~~

The occupied field survived a switch to Orchard / ChatGPT. A double click produced one write. Another review of the filled field blocked placement. Replacing or duplicating the field, changing its identity, changing the title, guide or preview and making the field read-only prevented entry. A dispatched blur event, Escape, Stop, typing a change and a competing edit also prevented entry. The harness held one answer until after Stop and another until after a newer review. Neither late answer replaced the current state.

### First measured runs

Times are milliseconds. The six turns on each path used the same failed check, guide, initial draft and intended destination. Medians include the first turn of each browser session. The new page checks four fields. The earlier demonstration has two.

| Path | Verified editable drafts | Median preview | Median through readback | Full range | Browser setup, both runs |
| --- | --- | --- | --- | --- | --- |
| Earlier demonstration | 6/6 | 41.77 | 73.91 | 64.90 to 263.17 | 615.26, 448.07 |
| Test handoff | 6/6 | 53.88 | 101.90 | 91.27 to 111.80 | 488.94, 462.56 |

The new path took 37.22 ms at the median from initiating the click through independent verification. Its median full turn took 27.99 ms longer. The app removes the shell step. These timings exclude human review, display latency and browser setup. The complete sessions including setup, three turns and teardown took 1163.33 and 960.82 ms for the earlier path and 975.39 and 998.85 ms for the new path. The second new session also captured a screenshot after a timed turn.

### Recheck after rebuilding

The standalone launch check passed. The packaged handoff passed six more turns, with a median of 126.73 ms from page load through readback and 30.45 ms from click through readback. Full turns ranged from 101.31 to 195.34 ms. The harness also checked Undo, recovery from unsupported input and a narrow window. The final readback of all four fields appears in `build/91503/relay/recheck.log`.

Both native runs reported zero misses. The existing recording checks read back the changing frames. The lookup, note, interruption, earlier Chrome and offline operator checks passed. The first image decode in the separate native search check took 23.56 seconds. The second run took 110 ms for that first decode. The handoff uses text sources and does not run that image check.

## Reproduce on the mini

Use the existing Chrome installation, the Playwright environment at `~/Services/kessik-local/vision/env/bin/python` and the system sandbox tool. Run these commands from Mac/Reach. The helper uses a temporary profile beside the app, denies IP networking and allows local Unix sockets. It opens only the packaged local page. The test uses no personal profile, clipboard, live account or desktop input.

~~~sh
wk run --slot xcode -- bash verify.sh
bash Checks/handoff.sh baseline
bash Checks/handoff.sh product
~~~

The separate [operator check](Operator/README.md) uses its previously prepared public directory and frozen executable. Run `python3 -IB Operator/smoke.py` with those prerequisites in place.

The product command checks the standalone preview, then exercises the packaged page. Inspect `build/91503/relay/review.png` and `verified.png` for the harness captures. The first measurements are in `baseline.log` and `product.log` in that same local folder.

The Mac button rendered offscreen. A physical click on that button and a physical focus change remain untested to keep the desktop untouched. The next check requires an owner-initiated launch on an idle desktop with the same disposable page. No live service integration or permission change is needed for that check.
