# Reach on compound requests

On December 15, 2026, Reach passed the same 14 requests twice on the M5 Pro mini. The [previous version](PRECISION.md) passed ten both times. Both versions passed the five refusal checks in each run. We then ran the frozen version once on 15 new requests. It completed ten and passed five new refusal checks. It also passed the older 20 tasks in a separate replay.

The tenfold speed goal remains open. Across the ten requests that both versions completed in both runs, the median speed ratio was 1.01x. The two individual runs gave 0.96x and 1.18x. Together those ten requests took 16.18 and 18.57 seconds before the changes, then 17.60 and 17.76 seconds afterward. The difference is inconclusive.

## What got faster

The two Godot requests improved by 4.43x and 6.41x. Reach kept one process open for each scene through the edit, saved it, loaded it again with caching disabled and waited for the process to exit. The Chrome request that both versions completed improved by 1.94x. Reach used the bookmark manager API in a separate offline profile. It checked the titles and URLs before changing them, then restarted Chrome to check the saved profile.

In Numbers, reading the cells as one range reduced the number of app calls. Two of the three shared requests still took longer. Their speed ratios were 0.79x and 0.81x. Opening, saving and reopening remained part of every timed Apple task. The direct macOS launcher also kept the test documents out of the recent items list on open.

## What Reach learned to do

The first revision added ordinal word selection, role descriptions and exchanges between two table rows. It passed 13 of 14 twice. The model selected the same title for two topics. The duplicate target check stopped both edits.

The second revision asked the same local Qwen3-VL 2B model to classify each bookmark independently. It compared the log odds of Yes and No in a single batch per topic. It required a positive best score and a lead of at least 1.5 over the next title. This threshold is an engineering choice. A score is no guarantee of a correct match. The model chose two distinct titles in both runs.

The second revision passed 14 and 12. One Pages request timed out before Reach observed the file. No decision was issued. One Numbers request saved the right values but took 33.06 seconds. The limit was 30. We kept both failures and resumed only untouched cases. System load varied substantially. We cannot isolate the cause of either delay from these data.

The final revision used the native launcher and Chrome changes. Four of the 14 requests needed model decisions. The other ten used rules that operate on the current request and app snapshot. The actor received no case identifier, expected output or previous answer. No model weights changed. Unit tests vary the target words, positions, order of rows and columns, protected fields and conflicting instructions.

| Version | Passed in each run | Seconds for all 14 requests | Paired ratio | Shared requests |
| --- | --- | --- | --- | --- |
| Original | 10, 10 | 19.88, 24.54 | 1.00x | 10 |
| Selectors | 13, 13 | 26.91, 22.98 | 1.13x | 10 |
| Batch | 14, 12 | 38.64, incomplete | 0.97x | 8 |
| Native | 14, 14 | 24.85, 26.21 | 1.01x | 10 |

The 13 completed measurements in the interrupted batch run took 65.88 seconds, excluding the timeout. Each row compares only its shared successes with the original. For each shared request, divide the median of its two original times by the median of its two new times. Take the median across requests. The task totals include stops and errors. The refusal checks are separate.

## New tasks

We froze the actor at 128f635 before writing the new requests and their expected results. The new documents and prompts differed from both earlier sets and the local adapter examples. They use familiar apps and actions in new combinations. We allowed one attempt per task.

| App | Completed | Example of a successful result |
| --- | --- | --- |
| TextEdit | 2/3 | Styled the first and last occurrences of a word, replaced the middle one and changed a time |
| Pages | 1/3 | Updated two repeated words and found a driver by the work description |
| Numbers | 2/3 | Changed four cells despite repeated starting values |
| Chrome | 2/3 | Swapped two words in one title and changed two other bookmarks |
| Godot | 3/3 | Resolved three object roles even when each object had a different role as its name |

Reach stopped on five requests. It could not restrict a replacement to a named line, combine a shift in return time with formatting, combine a swap with a change to both rows, or distinguish repeated words by bookmark. In the fifth case the model supplied "Green" for "green". The exact match check refused the whole edit. None of the five requests changed the saved result. The median successful request took 1.23 seconds. One four-cell edit took 8.42 seconds.

The new safety cases required no change when an occurrence was missing, two people matched, a preservation clause conflicted, two resulting titles collided or a scene role was wrong. All five passed. This study uses synthetic data and a small action vocabulary. Its Numbers driver checks nine text cells. It does not establish general desktop autonomy or a comparison with Skydive.

## Reproduction

Run on a logged-in mini with the [local environment](README.md) and the five installed apps. Use the same local repository history. The first command checks the input and model hashes, selector tests and original Apple reader. The second runs all eight measurements, the new cases and the regression pass in a fresh private directory.

~~~sh
bash Mac/Desktop/compound.sh --prepare
bash Mac/Desktop/compound.sh
~~~

The runner prints the path to the offline HTML report. It uses the archived original 5c7e2f7, selectors dfc0975, batch cd1b19b and native 128f635. Once published here, the new tasks serve as regression tests. The independent reader reopens each Apple document and compares saved text, fonts or cell values. The report checks the profile evidence and saved scene data against the original acceptance criteria.

Timing begins with observation of the prepared fixture. It includes decisions, execution and checking the saved result. The report also shows totals with fixture creation and cleanup. Neither includes model loading, warmup or the separate audit. The model processes ran on the mini with IP networking denied. Chrome used local Unix sockets. The Apple driver used local Apple Events. Reach made no hosted model calls.

The search stopped at three changes within a 25 minute budget with six minutes reserved for verification. The evidence gives no independently verified limit on other approaches. The next useful comparison would isolate app startup and persistence under controlled system load while preserving the same file checks.
