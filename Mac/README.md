# Kessik Mac preview

This page describes the preview at this revision. See the [product direction](../docs/product/VISION.md), [source assessment](../docs/product/ARCHITECTURE.md) and [first usable workflow](../docs/product/ROADMAP.md).

The task workspace uses temporary sample data. Find in a window reads one snapshot on this Mac. Ask mini and the two automated click tests use a paired Mac mini. None of these features calls a cloud model or uses a chat subscription.

Run `bash Mac/build.sh` from the repository root to build `build/Kessik Mac Preview.app` for macOS 26 or later. The ad hoc signature is for local testing.

## Find text in another window

In Kessik, press Shift-Command-F. You can also open Find in a window from the menu bar. Choose a window with Command-O or select Try sample. Type "show me pause task" in the sample. The gold outline marks the matching line. Type "Kessik" to find several lines. Command-G and Shift-Command-G move between matches.

Kessik takes one snapshot of the selected window. It reads the image on this Mac with Apple Vision and uses no chat allowance. It does not listen, send images, click controls or follow screen changes. Select the window again after a change. Check the recognized text before you press Shift-Command-C to copy the line to the local clipboard.

Stop discards pending results. Clear image or close the search window to discard the image and search text. An active recognition request can finish in the background. Its result cannot reopen the image. Copied text stays on the clipboard.

## Ask the mini to locate a control

Select Try sample. Type "How do I temporarily stop the current job?" Select Ask mini. Review the question and the recognized lines before selecting Send to mini. Cancel if you see information you want to keep on this Mac. The mini receives the displayed text, up to 80 lines and 4,800 characters, over SSH. Recognition can omit labels. Qwen returns a line number or declines. The preview marks the line and leaves the decision to you. Editing the question cancels the pending suggestion.

## Run the 60-second click test

Press Shift-Command-B in Kessik. Run one column at a time. In Manual, click the blue square. Mini per click asks the local model to pick a group of colors on each new grid. Mini rule asks the model to identify a unique target color. The mini then checks each new grid for a single match within 20 levels per RGB channel. It discards that rule when the run ends. Stop cancels a round and discards its partial score.

The app captures only its own test window. It samples the center of each of the 256 squares. The mini receives these RGB samples in row order. It has no access to the random seed or target index. The app sends the returned position directly to the grid through a mouse-down event. The test never moves the system pointer or sends a click to another app.

The score counts correct hits in 60 seconds. Each hit moves the target. The clock starts when the board requests the first draw. Reaction time includes drawing, capture, SSH, inference or rule evaluation, and event delivery. The last unfinished response does not count. Each run uses the same position sequence. The screenshot figures are external references. The test cannot establish how a general computer agent would perform across apps.

## Local setup and checks

The mini needs a local Qwen server named `qwen3.6-35b` at `127.0.0.1:8080`. Install `Mac/mini_agent.py` as `~/Services/kessik-local/agent-v1.py` on that machine. The script uses Python 3 from `/usr/bin`. It runs only on request and opens no listening port. The MacBook needs the trusted SSH alias `mini` and noninteractive login. The preview has no cloud fallback. Consider the local server's logging policy before sharing sensitive text.

Run `bash Mac/local-check.sh` to build `build/KessikLocalChecks`. Run the binary on the paired MacBook to check a sample question, the displayed grid and cancellation. The check sends only test data. For a timed comparison, build `bash Mac/click-test.sh`. Run the following in the same logged-in MacBook session. Use the same executable for both modes. Keep the test window visible. Run the report on either Mac with the two local files.

```sh
build/KessikClickTest model > build/model.json
build/KessikClickTest rule > build/rule.json
python3 -B Mac/Checks/click_report.py build/model.json build/rule.json
```

The timed executable uses a 384-point test window. The preview uses three 320-point boards. Scores can differ with window size, display, network and model load. The report rejects incomplete runs and misses.

## Kessik Reach

The [local desktop study](Desktop/README.md) measures how well three models can edit a document and annotate an image on the mini. It also tests a small adapter for planning actions. The study runs separately from the preview and uses only synthetic files.

## Check the preview

Run `bash Mac/check.sh --capture-own-window` in a logged-in Mac session. It disables network access for the test process. It uses a private test clipboard and captures only a window it creates. Omit the flag to skip the live window and keyboard checks. The test writes sample images to `build/`.

## Reproduce the search benchmark

Run both implementations on the same Mac with the same language, fonts and system version. When a shared build slot applies, run each script through that slot.

```sh
mkdir -p build
bash Mac/benchmark.sh reference > build/reference.csv
bash Mac/benchmark.sh current > build/current.csv
python3 -B Mac/Checks/summarize.py build/reference.csv build/current.csv
```

The reference reads the same pixels again for each query. The current version recognizes each new snapshot once. Both use the same Vision settings. This is a comparison of two implementations of a new feature. The original Mac preview had no window search.

Each round uses two rendered 1800 by 1200 task lists. The second moves a control, replaces a row and changes the appearance. Each list gets three queries. The check requires the expected count, order, exact text and location, including duplicates and a missing label. All 48 checks must pass. The first round warms the system. The report includes its first call separately.

Time starts with the image and query available. It ends after drawing the image and match marks to a bitmap. The median total covers seven rounds of six queries. Individual medians cover 14 first searches and 28 follow-ups. Window selection, capture, human input, display refresh and copying are outside this measurement. The separate live check times capture through verified copy, including polling, after recognition has warmed up.

## Try the flow

1. Select the Home transition task. Pause it and check that the choices stop accepting input. Resume it and choose an answer. The preview records one answer.
2. Start a new task. Choose Managed and select a builder. The right column shows who would receive the request.
3. Start the text with `@agent`. The assignment changes to the local agent. The same word in the middle of a request does not switch routes. Keep on this Mac also selects a local route.
4. Save the preview task. It stays a draft. Closing the window clears it.

## Next integration

The [Kessik Mac build plan](BUILD-PLAN.md) covers queue recovery, verification and independent measurement. Start with the shared task below.

Keep state on the mini. Build one task record for the phone and Mac. Include the project, checkout, request, owner, status, next action, question ID, version and allowed replies. Separate a question about the product from a request for access. Use a checked reply with an idempotency key. Reject a stale version or a reply for a different account.

The first test should send a synthetic question to both clients. Answer it on the phone. The Mac must show the answer after a reconnect and reject a second reply. The task must survive a closed provider session. Neither client may start a job or change a permission during this test.

The manager can propose work. The service owns permissions, privacy, spending limits, pause and resume. Use the existing project policy at dispatch. Never infer permission to move work to a different model from a refusal, a tool result or an attachment. Keep the local evaluation separate from live work.
