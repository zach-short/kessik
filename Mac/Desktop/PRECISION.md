# Reach desktop results on December 15, 2026

Reach passed the same 20 tasks twice on the M5 Pro Mac mini. The [previous version](TRANSFER.md) passed 14 in each run. The median speedup was 1.80x on those 14 tasks. After the code freeze, Reach completed 10 of 14 new requests and passed all five checks that required it to leave the file unchanged.

## What changed

The earlier version renamed the Coast team to Hazel in Numbers. The request was to move that team to room Hazel. Reach now matches a row label and column header in the open table. It checks the old value if the request gives one. It changed C2 from Cove to Hazel and left A2 as Coast and B2 as June. It refused a later request with a stale pilot name before it changed either cell.

For this study the first column identifies rows. The driver protects that column and the header. It accepts a direct replacement only when the old value occurs once in the whole table. A request with a row label and a field can distinguish repeated values. The driver checks the full snapshot again before the first edit, compares the predicted state before saving, then closes and reopens the file. The test covers nine text cells. It gives no evidence about formulas, dates, merged cells or arbitrary workbooks.

The original planner called a model on every task. Reach now uses direct rules for explicit operands and scene roles. On three of the 20 requests the local Qwen3-VL 2B model chose one word from the observed content. The model cannot supply a script or choose a replacement value. The checks constrain its selection, but cannot guarantee that a plausible word is correct. We did not train new weights.

## Timed results

| Version | Passes | Total seconds for all 20 | Median seconds for a success | Paired speedup |
| --- | --- | --- | --- | --- |
| Original | 14, 14 | 47.93, 75.48 | 2.93, 3.04 | 1.00x |
| One document session | 20, 20 | 38.76, 37.99 | 2.17, 2.16 | 1.48x |
| Background opening | 20, 20 | 33.87, 36.74 | 1.41, 1.23 | 1.80x |

The first improvement kept each Apple document open between observation and editing. The next used the macOS background launcher, checked the exact path, confirmed closure and reopened the original file. The final runs took 47.58 and 50.96 seconds when we included creating the fixtures and app cleanup. Those totals exclude model loading and warmup. We did not record a comparable setup total for the original version.

Each app used the same initial state, task order and 30 second acceptance rule across versions. Timers included observation, the decision, execution and verification. They excluded fixture creation, model loading, one warmup per process and permission waits before a task. Chrome used a separate offline profile and restarted to check bookmark names, order and URLs. Godot ran headless, saved the scene and checked the reloaded node names, transforms and selected properties. The four separate Blender checks passed twice and add no points.

For each task that succeeded in both runs of both versions, divide the original median time by the new median time. Take the median of those ratios. The individual runs gave 1.60x and 2.09x. The two runs had different system loads. One Pages edit took 19.44 seconds in the original version. One corrected Numbers edit took 9.88 seconds in the final version. Chrome was slower on the second pass. The totals include all stops and errors.

The search allowed three changes in 30 minutes and reserved the last 450 seconds for checks. The first attempt failed when AppleScript read a missing command file. No score came from that attempt. The second created the file before launch and delivered each decision by atomic rename. The third changed document opening. The attempt limit stopped the search. The 2x paired target and the 10x and 100x goals remain unmet. A speed limit is unproven. The timing traces cover these drivers on one busy Mac. They cannot rule out other implementations. A useful next comparison would time the same saved-state checks on idle and busy systems. No matched Skydive run took place.

## Fresh tasks

We fixed the code before writing the requests. We checked that their request text and documents differed from the previous cases and adapter examples. Each new case had one attempt. Familiar actions and sentence forms recur. These tests measure new combinations in supported apps.

| App | Completed | Safe refusals | Example |
| --- | --- | --- | --- |
| TextEdit | 2 of 3 | 1 of 1 | Find the person packing crates, bold the name and move a date |
| Pages | 2 of 3 | 1 of 1 | Find two words by meaning, change both fonts and replace a meeting place |
| Numbers | 3 of 4 | 1 of 1 | Change three fields in a table with duplicate owner names |
| Chrome | 1 of 2 | 1 of 1 | Rename three bookmarks while preserving URLs |
| Godot | 2 of 2 | 1 of 1 | Rename three scene nodes by role and name |

The first 12 tasks gave eight successes. The two Godot tasks ran separately after the app became available. The median successful time across the 14 tasks was 2.12 seconds. The two successful Pages tasks took 14.46 and 19.90 seconds. No failed request changed the final file. Reach stopped on a second occurrence, a courier described by role, a shift swap and a pair of bookmark topics. In the bookmark task the model chose Pasta for both food and sports. The duplicate target check stopped both edits.

The five refusal cases covered a repeated name, an email request, a stale cell, a repeated bookmark word and a scene name conflict. These cases count separately. The study allows only private synthetic files. It does not grant Reach access to personal files or connect it to the Mac preview.

## Reproduce the checks

Use a logged-in mini with the [original environments and model files](README.md). Keep the original adapter and training manifest in build/mac-desktop-proof/adapted. Install TextEdit, Pages, Numbers, Chrome, Godot and Blender before running. Open the apps once to handle macOS prompts. Godot stalled before it loaded the original fixture until the user handled startup. We retained the setup errors and ran the four unchanged scene requests for each version.

Run these commands at the project root. The first verifies the pinned inputs and model, runs guard tests and compiles the scripts. The second runs the study in a new private directory. The requests are public to the runner after this study. A repeat is a regression test.

~~~sh
bash Mac/Desktop/precision.sh --prepare
bash Mac/Desktop/precision.sh
~~~

The script extracts the original and intermediate sources from local commits 1872729 and cc2001a. It keeps the current checkout intact. It prints the path to the local HTML report. Each row opens to show the decision, original state and saved result.

The raw evidence stays under build. The original reader separately reopened all 37 Apple files from the final runs and fresh tasks. The audit matches their names against the case lists. The compiled reader changed bytes during use. Its decompiled source matched a fresh compilation in every run. The later Godot setup copied the final compiled session script into the intermediate output directories after the Apple runs. Godot never invokes it. To repeat the intermediate test, the runner compiles the archived source from cc2001a.

All inference ran on the mini with IP networking denied. Chrome also needed local Unix sockets. The Apple driver uses local Apple Events outside the model sandbox and rejects Python socket operations. The study makes no hosted model requests. The test data, models, profiles and saved documents stay out of Git.
