# Kessik Mac

Run `bash Mac/build.sh` at the repository root. Open `build/Kessik Mac.app` on macOS 26 or later. The app has an ad hoc signature for local use.

## Start and return to a request

Choose a folder with Command-O. Type the request. Open Workflow with Command-I to change the instructions or destination. Shift-Command-S shows what each device receives. For another request in this checkout, press Command-N. The selected request supplies the instructions and destination. Choose a different folder with Command-O to start blank. Use Tools > Dark workspace for a dark page.

Press Command-1 for All work. Failed checks come first, followed by Terminal reviews, suggestions and drafts. Check the path and six-character reference when titles match. Command-F searches paths, request text, references and status. Return selects a single match. Switching requests stops an unfinished model call.

Press Command-/ to ask about sharing, checks or waiting. Pick another target in the question menu without leaving the open request. The answers use a local lookup with a limited vocabulary. No question goes to a model, worker or phone. Each request keeps its own question in memory until you remove the request or quit. The paired client still saves edits to the main request on the mini.

After a Terminal review, choose Record a failed check to keep the expected result, observation and optional worker report together. A success claim cannot clear the failure. Update check lets you correct or remove the record. This Mac keeps these observations in plain JSON beside the workflow file, in `workflows.json.checks` or `pending.json.checks`. They stay out of handoffs and paired saves. Kessik cannot read Terminal results or verify the worker's report.

## Use the paired MacBook app

The paired build runs on the MacBook. Choose a MacBook folder with Command-O. The mini stores paired workflows and runs its model when you press Command-Return. A Terminal handoff still runs on the MacBook, in the folder you selected. The Mini only option excludes coding agents. The mini still saves your edits.

Kessik sends edits over SSH as you work. The mini receives the project path and checkout identity, instructions, request, attached text, suggestion, destination and review state. Selecting a file saves its text immediately. The model receives the request, instructions and any attachment only when you ask for a draft. There is no fallback to another model.

The mini keeps the paired library in `~/Library/Application Support/Kessik Mac/paired-workflows.json`. It is separate from standalone drafts and the private phone database. The MacBook keeps a plain JSON recovery file named `pending.json` in its own application support folder until the mini confirms the save. A save requires the version that the MacBook last read. A conflict lets you keep a copy and reload. Retry or relaunch can complete pending saves. Neither starts an agent or repeats a model request. The paired library has an 8 MB transfer limit.

The paired client waits for the mini to confirm a review save before opening Terminal. If the library changed elsewhere, keep a copy and reload before you try again. Check the version on screen. Recovery never reopens Terminal.

Press Shift-Command-T to read the latest event per job on the mini. Refresh updates the snapshot. The mini reads only shared event filenames. The list can include old or archived jobs and omit jobs with no retained events. A session end cannot establish success. Use the iPhone for private task text, notes and approvals.

### Build the pair

Run `bash Mac/build.sh --paired` on the mini. Install `build/workflows-v1` as `~/Services/kessik-local/workflows-v1` with mode 700 on the mini. The client uses the existing trusted SSH alias `mini` with noninteractive login and strict host checking. The helper runs once per request and opens no port. Put `build/Paired/Kessik Mac.app` in the MacBook Applications folder. This build uses the mini for drafting and needs no MacBook model.

## Prepare a change in the standalone app

Press Command-O and choose the project folder. Describe the result and how to check it. Add instructions that should apply to later requests in this project. You can attach one UTF-8 text file of up to 12 KB from the folder. Expand the filename to read what will go into the request.

Press Command-Return to draft locally. Kessik sends the request, instructions and any attachment to the model on this Mac. Use a trusted server with one model at `http://127.0.0.1:8080/v1` that supports `models` and `chat/completions`. The server can log the text. Kessik does not send the project path or search the repository for context. It has no cloud fallback. Stop cancels the request and discards late replies. Check the draft before you use it. Editing an input clears the previous suggestion.

Command-F finds a workflow by request or path. Command-N reuses the selected project, instructions and destination. It starts with a blank request and no attachment or suggestion. Choosing a different folder starts a separate local workflow. Kessik saves text, including attachments, in plain JSON under `~/Library/Application Support/Kessik Mac/`. Use Remove request in the header menu to remove its entry. The mini remains the authority for live tasks. These drafts do not sync to the phone.

## Review a handoff

Leave This Mac selected for local work. A leading `@agent` excludes coding agents. In the paired build it still sends edits to the mini. For a direct handoff, skip the local draft. Choose Codex or Claude Code. A local suggestion goes into the brief only if you select Include in handoff. The request and the final brief must each fit in 32 KB.

Press Command-K to inspect the folder, executable and complete prompt. Kessik looks for the selected command in `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin` and `~/.npm-global/bin`. Open Terminal review creates a single-use local review. Press Return alone to cancel. Type `send` and press Return within five minutes only if you want the agent to start. It receives the displayed prompt as one process argument in that folder. Other local processes may see the argument. The agent can read files and use its own account, network and permissions.

Kessik checks the folder identity, ordinary Git HEAD and loose branch references when available, and any attached text. It cannot detect every working tree change or a branch switch behind a worktree link. Check Terminal before repeating a request. Kessik records the review attempt and never resends it on launch. Copy to a new local draft lets you recover after cancellation.

## Check the workflow

Run `bash Mac/check.sh` to test with network access disabled. The checks use a disposable project and substitute executables. The receiving process checks the argument count and writes the prompt in its working directory. The test compares the full text and rejects a missing suggestion. The workflow checks use an invisible, nonactivating panel. They exercise the native review sheet, request and question focus, switching and recovery. The paired checks use a temporary mini store, a substitute model reply and a test recipient. Inspect the native renders in `build/workflow-*.png`. The data in these images is synthetic. Run `build/workflow-check --live` after the checks to send only the synthetic search-filter example to the local model. This still uses the test recipient. Inspect the result for invented constraints. Keyword checks alone cannot prove the brief is useful.

The following window tools run separately. Their sample image uses the original preview and has no access to saved workflows.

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

## Paired mini setup for the window tools

The mini needs a local Qwen server named `qwen3.6-35b` at `127.0.0.1:8080`. Install `Mac/mini_agent.py` as `~/Services/kessik-local/agent-v1.py` on that machine. The script uses Python 3 from `/usr/bin`. It runs only on request and opens no listening port. The MacBook needs the trusted SSH alias `mini` and noninteractive login. The preview has no cloud fallback. Consider the local server's logging policy before sharing sensitive text.

Run `bash Mac/local-check.sh` to build `build/KessikLocalChecks`. Run the binary on the paired MacBook to check a sample question, the displayed grid and cancellation. The check sends only test data. For a timed comparison, build `bash Mac/click-test.sh`. Run the following in the same logged-in MacBook session. Use the same executable for both modes. Keep the test window visible. Run the report on either Mac with the two local files.

```sh
build/KessikClickTest model > build/model.json
build/KessikClickTest rule > build/rule.json
python3 -B Mac/Checks/click_report.py build/model.json build/rule.json
```

The timed executable uses a 384-point test window. The preview uses three 320-point boards. Scores can differ with window size, display, network and model load. The report rejects incomplete runs and misses.

## Kessik Reach

The monitor menu at the foot of the sidebar in `WorkflowDesk.swift` marks the entry point. It has no connection or desktop permission. When the Reach client is available, replace the two informational lines with its reviewed entry action. Keep permission and target selection inside Reach. Opening the menu must leave the current request, attachments and Terminal review private.

The [local desktop study](Desktop/README.md) measures how well three models can edit a document and annotate an image on the mini. It also tests a small adapter for planning actions. The study runs separately from the preview and uses only synthetic files.

## Check window search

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

## Next integration

Keep state on the mini. Build one task record for the phone and Mac. Include the project, checkout, request, owner, status, next action, question ID, version and allowed replies. Separate a question about the product from a request for access. Use a checked reply with an idempotency key. Reject a stale version or a reply for a different account.

The first test should send a synthetic question to both clients. Answer it on the phone. The Mac must show the answer after a reconnect and reject a second reply. The task must survive a closed provider session. Neither client may start a job or change a permission during this test.

The manager can propose work. The service owns permissions, privacy, spending limits, pause and resume. Use the existing project policy at dispatch. Never infer permission to move work to a different model from a refusal, a tool result or an attachment. Keep the local evaluation separate from live work.
