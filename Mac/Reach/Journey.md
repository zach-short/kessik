# From a failed check to an unsent draft

## Local proof plan

Start at 06:05:31 UTC on December 16, 2026. Use one product increment with a 30 minute active limit. Reserve eight minutes for proof and handoff. No performance search. Preserve the 4b91383 evidence.

Use a failed check with an unrelated first guide entry and a match far down the guide. Require the exact check, matching detail and question in the intended editable field. A preview and a successful action reply are insufficient. Read the values independently. Keep the other fields and sent lists intact. Exercise a destination correction, an occupied field, Stop, conflicting sections, missing evidence, a changed source or identity, a competing edit and an action receipt without text. A confirmation must follow the current review. Do not count a preview or an early confirmation as consent.

Use the packaged offline Chrome page and a separate local public-protocol simulation. Keep each transcript and the independent final state in the checkout. Never attach to the personal browser or a live chat.

## Try the product

1. Open `build/91503/Reach.app`. Leave the request box empty. Select **Test handoff**.
2. In the offline test window, expand **Choose a test guide**. Choose [Reporting-guide.txt](Checks/Reporting-guide.txt) for Example. The page accepts synthetic text only. Each entry has a heading and one guidance line. Use up to 200 entries in a file up to 48 KB.
3. Type "Which check just failed?" and press Return. Ask "What does the guide recommend?" Then type "Use both to draft a concise question for Claude". You can also ask all three in one request.
4. Check the highlighted entry, the proposed field and the full text. Select **Place draft** once. Edit the local field to check it. Close the disposable window to discard its contents.

Try "ChatGPT instead" before placement. The Example / ChatGPT field has an existing draft. Reach preserves it. Type "Actually, use Orchard instead" to prepare a different draft in the other project. Each project has its own guide. Stop, Escape or leaving the page cancels a pending review. Selecting a different guide clears the prior proposal. The trusted button click is the only way to place text on the page.

The page sends the question history and local test sources to the bundled Reach executable. The Mac app and offline adapter use the same Swift question matcher, conversation and draft eligibility check. The page shows choices or the available failure when it cannot establish a unique reference. A typed question or an answer is never itself a click.

## Reproduce in Mac/Reach

The prepared public-only folder contains the public protocol and rules. No evaluator is required. The first command measures the archived operator. The second builds the app and operator, runs the existing checks and exercises both disposable destinations. The last command checks interruption while simulated entry is pending.

~~~sh
python3 -IB Checks/journey.py baseline
wk run --slot xcode -- bash Checks/verify-journey.sh
python3 -IB Checks/pending-draft.py
~~~

The public interface has no live driver. See [the adapter contract](Operator/README.md) for the exact confirmation, focus, identity and readback requirements. Outside the disposable test page, the Mac product continues to show manual transfers. No result here verifies a real chat app, account, website, interactive terminal or physical desktop click.

## Observed results

The product revision is `b4356d903af0082872a92fabc6481e47586bb8ee`. The following commit contains the adapter and this report. The earlier revision and evidence are archived under `build/91503/frozen-4b91383`. New logs, screenshots and simulation transcripts are in `build/91503/journey`.

### Packaged Chrome page

The harness supplied the synthetic guide, typed requests and clicked the confirmation button in headless Chrome. The bundled executable chose entry 32 of 36. The page rechecked the proposed field, focus, source and text, then read the values back. Separately, the harness checked the four field labels and all four values. It found the following text only in Example / Claude.

~~~text
Example | FAIL  Export index
Export index - Count the rows in the regional file.
What should I check first, and how can I verify the fix?
~~~

The harness edited that field after verification. It also verified a corrected Orchard / ChatGPT draft and a draft after selecting one of two related headings. The occupied Example / ChatGPT field stayed unchanged. Preview and cancellation caused no entry. Identical headings with opposite guidance required a choice. The follow-up draft retained the selected guidance. A missing match left the failure visible and disabled entry. Inspect `placed-0.png`, `placed-3.png`, `choices.png`, `resolved.png` and `chrome.log`.

### Public simulation

The archived operator stopped after reading only the log in all 13 original local cases. It failed to separate the requested draft style from the check name. The new operator met the checks in all 13. Two cases required successful placement, one in the original field and one in a corrected destination. The other eleven checked refusal, clarification or interruption. The synthetic desktop supplied the confirmation after preview, tracked the text and sent list and wrote its own final state. A false success receipt with no text in the field produced a stop without retry.

The four additional pending-entry checks verified one delayed completion and cancellation on Stop, active input and loss of permission. Inspect `before.log`, `after.log`, `pending.log` and the final lines in `place.jsonl`, `redirect.jsonl` and `false-receipt.jsonl`. These are local observations. Independent challenge results are unknown.

### Earlier checks and remaining boundary

Both offscreen native runs had zero misses. The earlier language checks retained 16 of 16 on each interface. The six earlier Chrome placements and the operator smoke tests passed. The first image recognition in the separate native lookup check took 26.91 seconds. This journey uses text. No timing search ran.

The owner still selects the guide, resolves any ambiguity and confirms the current destination and text. Other Mac destinations require manual transfer. Independent verification requires a public simulation that provides the active test field, a fresh owner confirmation after review and a readable final draft and sent list. Without that consent or evidence the adapter cannot verify completion.

| Tested executable | SHA-256 |
| --- | --- |
| Reach | `668e3fc0eff603f801f5ea2340fcad355eb2ff1b750496c1ccd49e5791a27469` |
| reach-operator | `3319f9c3b94c0049b92272cd336d278abef13e747c52e2ebf7f6777dca7e520c` |
