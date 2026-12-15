# Kessik Reach

Reach is an experiment in giving a local model a goal and letting it operate desktop software. This folder runs on the Mac mini. The Mac preview does not load the adapter or control other apps.

**Use test files only.** In the [Apple app study](APPLE.md), Reach passed the fixed 15 requests twice. It completed 11 of 18 new requests. On one new safety check it chose between two people who both fit a role and saved an edit. It should have stopped.

The [compound request study](COMPOUND.md) covers the two 14/14 runs, the timing comparison and 15 new requests. The [desktop benchmark](PRECISION.md) covers the earlier Numbers fix and two 20/20 runs. The [first Mac app test](TRANSFER.md) describes the original 14/20 result.

## First results from December 15, 2026

The mini used an M5 Pro, 64 GB of memory and macOS 27.3. It ran two passes of the same ten tasks. Both passes gave the same set of successes for each method. The last column includes failures and early stops.

| Method | Pass 1 | Pass 2 | Median time for a success | Time for all 20 attempts |
| --- | ---: | ---: | ---: | ---: |
| Qwen3-VL 2B with a screenshot per action | 5/10 | 5/10 | 706 ms | 21.81 s |
| UI-TARS 1.5 7B with a screenshot per action | 2/10 | 2/10 | 5,386 ms | 82.15 s |
| GTA1 7B with a screenshot per action | 2/10 | 2/10 | 5,337 ms | 82.70 s |
| Qwen3-VL 2B with one plan | 1/10 | 1/10 | 204 ms | 2.88 s |
| The same planner with LoRA | 8/10 | 8/10 | 209 ms | 3.89 s |

The planner with LoRA passed all four Labelme tasks and four ReText tasks. It proposed an unsupported command for the mobile status change. The runner refused it. The planner also formatted "checklist" in the title instead of "preview" in the body. The file check caught the wrong edit after the test app saved it. Keep this experiment away from user files.

The screenshot baseline and the adapted planner both passed four tasks on both runs. Across those eight observations per method, the median fell from 1,014 ms to 158 ms. The ratio of medians was 6.4. That comparison includes the change in how Reach uses the apps. Comparing the last two rows isolates the effect of training on completion. The two rows have different sets of successes.

The median load time for the adapted model was 2.65 seconds. The timer for a task starts with the app and model ready. The first request after launch will take longer.

The test used one synthetic checklist in two real Qt applications running offscreen. It does not measure the MacBook connection, macOS window selection, user interruptions or performance on new documents. [OpenAI measured Skydive on OSWorld 2.1](https://openai.com/index/meet-skydive/). There is no Skydive run on this workload. A speed ratio against Skydive would have no basis.

## How the study works

ReText opens a fresh Markdown file for each task. The operator must move a meeting, reassign work, change a status or format one of three words. The file must match every expected byte. The editor contents must agree with the file.

Labelme opens an image of the ReText document. The operator must mark the date, owner, location or status that answers a question. The saved file must contain exactly one point with the correct label inside the expected word. The input image must stay intact.

The control run uses known positions to check the ten tasks. The three vision models get a screenshot and one target description at a time. The runner supplies the order of actions and types the requested replacement. It sends mouse events only to the permitted widget. A point outside that widget stops the task. The runner never adjusts a model coordinate. The results apply to the prompt, parser and 4-bit conversions in this folder.

The planner gets the whole request and the editor text or Apple Vision text from the loaded image. It chooses one command. The runner finds the word and operates the widgets through Qt. The planner never gets the expected edit, coordinates or answer. Both methods use the same files, app events and checks. An invalid response, a blocked operation or more than 30 seconds fails the task. The time limit is a scoring rule.

The timer includes observation, model generation, input, app processing and checking the saved file. It excludes app launch, fixture preparation, model load, one warmup request per process and writing the evidence. Each model runs alone in the study. Other services on the mini remain active. The second pass reverses the model order.

## Training and stopping rules

The mini trained 1,605,632 parameters in a separate rank 8 adapter on 64 fictional concert requests. The update took 16.24 seconds. The training script checks the base file hash before and after. The adapter changes only the language model attention projections. The [MLX-VLM training guide](https://github.com/neywa-labs/mlx-vlm/blob/main/docs/training.md) describes how the base stays frozen.

The training documents and answers differ from the test data. The requests share the same command types and similar wording. The two runs test repeatability. A new set of requests and documents is needed to test generalization.

The study allowed two changes in 20 minutes with five minutes for checks. The first change used a single plan. The second trained the adapter. Acceptance required more successes without losing any baseline success, or at least 10 percent less time at equal quality. The adapted planner lost the status edit. Neither change met the acceptance rule. The study stopped at the attempt cap.

The stretch required 10/10 twice and a tenfold reduction in median time on shared successes. The observed ratio fell short. Any performance limit remains unproven. The next test should use unseen documents, multiple occurrences of a word and a check of the proposed edit before saving.

## Repeat the study

Use Python 3.12.16 on Apple silicon. The setup needs public package and model downloads. Use a new output folder. Keep model weights, training output and screenshots out of Git. Run the following commands from the repository root. Use the local Xcode slot for the Swift build.

~~~sh
V="$HOME/Services/kessik-local/vision"
D="build/reach-new"
mkdir -p "$D"
uv venv "$V/env" --python 3.12.16
uv venv "$V/apps" --python 3.12.16
uv venv "$V/labels" --python 3.12.16
uv pip install --python "$V/env/bin/python" -r Mac/Desktop/requirements.txt
uv pip install --python "$V/apps/bin/python" -r Mac/Desktop/editor.txt
uv pip install --python "$V/labels/bin/python" -r Mac/Desktop/labeler.txt
P="$V/env/bin/python"
"$P" -IB Mac/Desktop/fetch.py "$V/models"
wk run --slot xcode -- swiftc -parse-as-library -O Mac/Desktop/Words.swift -o "$D/words"
~~~

Skip environment creation and installation when the pinned environments already exist. The run script denies network access to the test process and its children. The rules apply to training and inference. The scripts use temporary profiles and restrict all app input to the test windows.

~~~sh
bash Mac/Desktop/run.sh "$D/suite" vision
bash Mac/Desktop/run.sh "$D/native" native
bash Mac/Desktop/run.sh "$D/adapted" adapted
"$P" -IB Mac/Desktop/check.py "$D" qwen tars gta native adapted
"$P" -IB Mac/Desktop/report.py "$D"
QT_QPA_PLATFORM=offscreen /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' \
    "$P" -IB Mac/Desktop/replay.py "$D"
~~~

Open "Kessik Reach.html" inside the output folder. Select a score to inspect the saved work. The replay checks each recorded request and action in a fresh app session without calling a model. It does not measure speed. A change in fonts, platform or even a transient status message can change the screenshot hash.
