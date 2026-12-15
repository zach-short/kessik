# Kessik Mac preview

This native SwiftUI app is an offline interaction test. It shares the landscape renderer with Kessik Home. It has no server connection, file access to projects, provider credentials or paid model calls. Window state is temporary.

Run `bash Mac/build.sh` from the repository root to build `build/Kessik Mac Preview.app` for macOS 26 or later. The ad hoc signature is for local testing.

## Find text in another window

In Kessik, press Shift-Command-F. You can also open Find in a window from the menu bar. Choose a window with Command-O or select Try sample. Type "show me pause task" in the sample. The gold outline marks the matching line. Type "Kessik" to find several lines. Command-G and Shift-Command-G move between matches.

Kessik takes one snapshot of the selected window. It reads the image on this Mac with Apple Vision and uses no chat allowance. It does not listen, send images, click controls or follow screen changes. Select the window again after a change. Check the recognized text before you press Shift-Command-C to copy the line to the local clipboard.

Stop discards pending results. Clear image or close the search window to discard the image and search text. An active recognition request can finish in the background. Its result cannot reopen the image. Copied text stays on the clipboard.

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

Keep state on the mini. Build one task record for the phone and Mac. Include the project, checkout, request, owner, status, next action, question ID, version and allowed replies. Separate a question about the product from a request for access. Use a checked reply with an idempotency key. Reject a stale version or a reply for a different account.

The first test should send a synthetic question to both clients. Answer it on the phone. The Mac must show the answer after a reconnect and reject a second reply. The task must survive a closed provider session. Neither client may start a job or change a permission during this test.

The manager can propose work. The service owns permissions, privacy, spending limits, pause and resume. Use the existing project policy at dispatch. Never infer permission to move work to a different model from a refusal, a tool result or an attachment. Keep the local evaluation separate from live work.
