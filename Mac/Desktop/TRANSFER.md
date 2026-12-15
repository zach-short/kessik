# Reach on new Mac tasks

Reach passed all ten original tasks on two runs. It completed 14 of 20 new requests across five applications. The new requests were short edits to synthetic files. This study does not establish performance on other workflows or a speed comparison with Skydive.

**Keep the driver on test data.** In Numbers, Reach changed the team name to Hazel instead of setting its room to Hazel. The check caught the error after saving. Five other tasks stopped without making a change. The next safety check should identify the row and column and verify the proposed change before writing the document.

## Results on the mini

| Application | New requests passed | Median time for a pass |
| --- | ---: | ---: |
| TextEdit | 3 of 4 | 3.50 s |
| Pages | 3 of 4 | 3.68 s |
| Numbers | 2 of 4 | 4.03 s |
| Google Chrome | 3 of 4 | 0.66 s |
| Godot | 3 of 4 | 0.23 s |

The median successful time was 3.50 seconds. The median model call took 109 ms across all 20 requests. The rest of the task includes app control and checking the saved result. Apple document checks reopen the file several times. Chrome restarts an isolated profile. Godot loads the saved scene. Each task starts with the model ready. These results exclude setup, calibration and time waiting for user permissions.

TextEdit, Pages and Numbers use local Apple Events. The driver checks text and word fonts or all nine values in a table. Chrome uses the bookmark manager in a separate headless session. The check covers titles, order and URLs. Godot runs in background mode. The driver checks names, transforms and selected scene properties. The same four decisions gave the same outcomes in Blender. That replay adds no new requests.

The six failures all involved indirect references. Twice the model identified the correct name but the guard required the user to say it explicitly. Reach kept that guard throughout the study. The failed edits do not prove a limit on local models.

## What changed

The starting revision was 3c5c75c. The same adapter, checklist, images, action limits and scoring code ran twice with each version. The starting version passed eight tasks both times. The new version checks simple edit instructions against the generated command. It uses the exact operands when the request specifies them and the document contains a single match. The original model proposals stayed the same. This corrected a command verb and a reference to the wrong word.

The target was ten passes twice without losing any previous success. The search stopped after one of two allowed changes. It had a 20 minute budget with six minutes reserved for checks. All 40 recorded outcomes reproduced in fresh sessions. The updated median of 175 ms includes two new successes. Across the same eight successes the median changed from 197 to 191 ms. A speed gain is inconclusive.

The planner stayed fixed for the new tasks. The first spreadsheet fixture with June as a name failed the initial data check because Numbers converted June to a date. The driver now sets the cell format to text before loading the fixture. The model saw that request once. Application retries used separate warmups.

## Reproduction

Use the environments and previous outputs from the [original study](README.md). Set D to the directory containing its suite, words executable and adapted model. Run in a logged-in Mac session with the apps installed. Use a fresh F directory. The commands below create new synthetic files. They never use the normal Chrome profile. The Apple driver needs Automation permission for each app. It uses the local application scripting interface. The inference worker runs with networking denied. No cloud service or chat subscription is required.

~~~sh
set -eu
umask 077
P="$HOME/Services/kessik-local/vision/env/bin/python"
B="Mac/Desktop"
D="build/mac-desktop-proof"
F="build/reach-repeat"
mkdir "$F"
export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_HUB_DISABLE_TELEMETRY=1
export DO_NOT_TRACK=1 TOKENIZERS_PARALLELISM=false QT_QPA_PLATFORM=offscreen
deny='(version 1)(allow default)(deny network*)'
local_socket="$deny(allow network* (local unix-socket))"
"$P" -IB "$B/unseen.py" "$F/holdout.json" 732914
/usr/bin/sandbox-exec -p "$deny" "$P" -IB "$B/regression.py" "$D" "$F/start"
/usr/bin/sandbox-exec -p "$deny" "$P" -IB "$B/regression.py" "$D" "$F/binding" --bind
/usr/bin/sandbox-exec -p "$deny" "$P" -IB "$B/proof.py" "$D" "$F"
osacompile -o "$F/apple.scpt" "$B/apple.applescript"
"$P" -IB "$B/transfer.py" "$D" "$F/transfer" "$F/holdout.json"
/usr/bin/sandbox-exec -p "$local_socket" "$P" -IB "$B/transfer.py" "$D" "$F/transfer" "$B/extra.json" Chrome
/usr/bin/sandbox-exec -p "$deny" "$P" -IB "$B/transfer.py" "$D" "$F/transfer" "$B/extra.json" Godot
/usr/bin/sandbox-exec -p "$deny" "$P" -IB "$B/repeat_scene.py" "$F/transfer"
"$P" -IB "$B/transfer_report.py" "$D" "$F"
~~~

Open "Reach - Mac tasks.html" in F. Select any result for the request, proposal, before and after text and elapsed time. The scene case identifiers in extra.json preserve their original Blender names. The runner maps them to Godot for the first pass. Keep the model files, local test documents and measurements out of Git.
