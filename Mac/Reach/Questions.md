# Understanding local work

## Frozen comparison

Start at 05:31:30 UTC on December 16, 2026. Use a single corrective pass of at most 30 minutes outside the build queue. Reserve eight minutes for checks and handoff. No speed tuning.

Use Checks/questions.py on the unchanged standalone app at 8395822 and operator at 9bdb688 before changing the shared code. Run the same file on the repaired pair. Compare the final response class, required evidence, forbidden stale text and specified read targets. A manual preview requires preview text and a blocked transfer on the wire. No action calls are valid. The public interface runs in its own public-only directory. Inspect any miss. Keep a fresh set for one check after repair. These are local checks written for this pass. No evaluator material is involved.

## What changed

Both executables use the same request and conversation code. Reach separates a check question, a reference for a failure, a named search, a status request and a preview. Exact words take precedence over a small spelling correction. The resolver keeps the selected evidence for follow-ups. A different named search starts from the new source. Replacing a snapshot clears the previous result and choices.

For a reference, the app looks up the selected failure in Chrome. It can show the matching heading and the text under it. When the guide has no match, Reach reports the gap. It does not offer the log alone as the guide. For multiple failures, choose a number or a distinct phrase. The Mac app also lets you select the line with a button.

Request interpretation uses local rules. It has no language model, general understanding of slang or access to external documentation. Unstructured Mac snapshots supply lines in reading order. A matching line can be followed by an unrelated line. The protocol can preserve explicit section boundaries when the source supplies them. A match is evidence from the supplied text. It cannot prove that a suggested fix will work.

## Run locally

Use the prepared public-only folder in this checkout. Run these commands in Mac/Reach on the mini. The baseline command uses the archived app and operator binaries. The verification script builds the app and operator, runs the original regression checks, the offline Chrome handoff and the frozen comparison. The last command is the separate fresh check.

~~~sh
python3 -IB Checks/questions.py baseline
wk run --slot xcode -- bash Checks/verify-questions.sh
python3 -IB Checks/fresh-questions.py
~~~

Open `build/91503/Reach.app` with the built-in sample projects. Ask "What went wrong?" Then ask "How does the documentation suggest fixing it?" Try "Cedar instead". Check that the answer changes from token renewal to cache cleanup. A draft preview needs manual transfer outside the disposable Chrome test.

The executable for the public protocol is `build/91503/reach-operator`. Use the [offline launch instructions](Operator/README.md). The app comparison calls the actual executable with `--json`. The protocol comparison drives the executable with synthetic observe and read replies. Both run with networking denied. The native check renders a separate view offscreen and reads its pixels. None of these checks use live input, a personal browser or a connected service.

## Observations on December 16

| Local checks | Earlier Mac app | Repaired Mac app | Earlier operator | Repaired operator |
| --- | --- | --- | --- | --- |
| Frozen requests | 2/16 | 16/16 | 2/16 | 16/16 |
| Fresh requests, one run | Unmeasured | 9/10 | Unmeasured | 9/10 |

Each count includes correct clarifications, refusals and stops. The Mac and operator sets share 12 frozen requests and eight fresh requests. The remaining checks exercise interface-specific behavior. These counts do not measure independent evaluation performance or successful desktop actions.

The baseline refused ordinary build questions before a read. It could give the failure alone for guide questions and keep an old failure next to a new Chrome lookup. A refusal with the wrong explanation also counted as a miss. The first comparison and final rebuild both passed all frozen checks. A changed source changed the returned instruction from "Measure the west seam." to "Confirm the glyph count." In the operator trace, the named reference query read Chrome alone. The question about a failing check and its guide read iTerm2 and then Chrome. Two matching windows caused a question before either read.

Both fresh runs missed the same request, "What went sideways with the tests?" Reach did not recognize the idiom. The operator made no read. "What went wrong?" is supported. The fresh set remained closed after that observation. Other fresh results included correcting a project before reading, matching a misspelled heading, keeping a selected section while asking for a destination and stopping before a pending read.

The two offscreen native runs reported zero misses. They included the changed-source rendering in `build/91503/local-question.png`, recorded frame checks, note handling and cancellation. The operator smoke checks and six disposable Chrome placements with independent readback passed. The first image recognition call in the existing lookup test took 26.14 seconds in one run. The next run started at 106 ms. There was no timing search.

The product revision is `cd2758acfeb799510ead65b47fd0c082719d4f1c`. The following operator commit contains this report. Under `build/91503/correctness/`, compare `before.log`, `after.log` and `fresh.log`. The folder also holds the frozen test hashes, binary hashes, smoke results and regression logs. The archived binaries and earlier proof are in `build/91503/frozen-8395822/`.

| Executable | SHA-256 of tested file |
| --- | --- |
| Reach | `27f39edb781d00e91da30ecdf3a65ea28be1998e5fdc36b35b9496fd4c6ed42c` |
| reach-operator | `3bc62943222edc174a3a798eec9fb775eb30023cddc867ade694a956975ac9eb` |

The next dependency is an independent run of this operator revision through the unchanged public protocol. The public start packet creates one conversation. The harness must supply corrections in observations during that conversation. No real input or permission change is required.
