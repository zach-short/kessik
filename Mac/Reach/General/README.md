# Reach general operator

Reach now sends a request that no narrow skill handles to a general operator. The operator observes the target, asks a language model for the next actions, performs each action as soon as the model finishes writing it, and observes again. It reports success only when a fresh observation shows a change that the plan said would mark the goal. The bar shows the state (thinking, acting, waiting, stopped, paused) and the computer, app and window that Reach will affect.

The bounded engine stays for the narrow verified skills. Today one skill keeps its own path: "Bring Chrome forward" while Chrome runs. With Chrome closed, the same request goes to the operator, which can open Chrome.

## Parts

| File | Role |
| --- | --- |
| `operator_loop.py` | Session: requests, corrections, Stop, takeover, approval, the observe-plan-act-verify loop and the JSON-line service for the bar |
| `planner.py` | Claude Code CLI as planner. One process is kept started, so a request pays model time only. Each task has its own process, and Stop kills it |
| `backends.py` | Testbed (own window, real effects), SimMac (dry run), Mac (real, allow list only) |
| `Testbed/Testbed.swift` | Disposable window with a web view. It never takes focus and never touches another app |
| `run_scenarios.py`, `scenarios.json` | Frozen scenarios and the ground truth checks |
| `../UI/OperatorClient.swift` | The bar's link to the service. `Bar.swift` shows the state, target, answer and Approve |

## Safety rules in code

- Every effect checks the task generation under a lock just before it runs. Stop, a correction or a takeover changes the generation and kills the planner process, so a late reply cannot act.
- In the testbed the page itself refuses an effect when the person has used the window since the last observation. The check and the effect happen in one page step.
- A click on a control named send, submit, post, delete, buy, pay and similar words, or Return in a text field, waits for Approve. Silence never approves. The wait ends as declined.
- A field that the person edited is never overwritten.
- The Mac backend refuses every app that is not in `REACH_ALLOW_APPS`. The list is empty by default.
- Hiding the bar does not stop work. Stop does.

## Launch

Build the app from `Mac/Reach`. The build also bundles the operator and the testbed. The scenario harness uses `build/general/testbed`:

~~~sh
bash build.sh
mkdir -p build/general && swiftc -O -parse-as-library General/Testbed/Testbed.swift -o build/general/testbed
~~~

Open `build/91503/Reach.app`. Type a request in the bar and press Return. By default the operator uses the real Mac backend with an empty allow list, so it plans and then reports that the app is not allowed. To see real effects in a disposable window:

~~~sh
REACH_OPERATOR_BACKEND=testbed build/91503/Reach.app/Contents/MacOS/Reach
~~~

Then ask, for example, "open the project plan", or "which folder has the budget sheet?". `REACH_OPERATOR_MODEL` selects `haiku` or `sonnet`. `REACH_OPERATOR_BACKEND=off` returns to the bounded engine only.

Run the scenarios and the client link check (each scenario briefly shows a testbed window that does not take focus):

~~~sh
cd General
python3 run_scenarios.py --model sonnet --trials 2 --out ../build/general/sonnet.jsonl
python3 report.py ../build/general/sonnet.jsonl
cd .. && swiftc -O -parse-as-library UI/OperatorClient.swift General/Checks/ClientCheck.swift -o build/general/clientcheck && build/general/clientcheck
~~~

## Owner step for a real Chrome run

The dry runs produce and check the plan. A real run needs the owner's decision, because it launches Chrome. It uses a separate profile and never touches the normal profile or its windows. The isolated instance reports its tab address on a local port, so verification needs no new permission.

1. Quit Chrome yourself if you want to test the closed-Chrome case. Otherwise the isolated instance opens beside your normal one.
2. Run, from `Mac/Reach/General`:

~~~sh
REACH_ALLOW_APPS="Google Chrome" REACH_CHROME_PROFILE="$PWD/../build/general/chrome-profile" \
  python3 operator_loop.py serve --backend mac --model sonnet
~~~

3. Type `{"type": "request", "text": "Open Google Docs in Chrome"}` and press Return. Then try `{"type": "request", "text": "find videos about horses"}`. Type `{"type": "stop"}` to stop.
4. Expect Google Docs to redirect the fresh profile to a Google sign-in page. Then the address check fails and Reach must report that it could not verify the result. Do not sign in with a real account in this profile.
5. Close the isolated Chrome window and delete `build/general/chrome-profile`.

Clicks and typing in other apps need Accessibility access for Reach, and reading other windows needs Screen Recording. Neither is granted. Grant them only if you choose to test those effects.

## Evidence, December 16

The scenarios were frozen in `scenarios.json` before any prompt change. [The table](evidence/table.md) has every run. The raw events are in `evidence/*.jsonl`. Times start when the request reaches the operator, with a started planner process. Dry runs use the real planner and a simulated Mac. Testbed runs make real effects in the disposable window. Replays use a recorded plan.

- Sonnet with streamed actions passed all six scenarios and both guards in 2 of 2 trials, with no wrong action and no unsupported claim. The first model feedback took 0.8 to 3.2 seconds. A verified result took 1.3 to 4.7 seconds.
- Haiku passed the same runs but was slower, because it often thinks before it answers (2.5 to 6 seconds to the first correct action in the testbed). One earlier Haiku smoke run asked the person instead of opening the folder that held the document. A general rule about containers removed that in the later runs.
- The verifier check: a mutant that reports success without a new observation, and a mutant that accepts a check that was already true before acting, each produced an unsupported claim against the ground truth. The real verifier made no claim in the same conditions.
- The Swift client check drove the bar's `OperatorClient` against the testbed: thinking, acting, done and verified in 2.6 seconds, then Stop.

Limits: the testbed clicks are page events at the planned coordinates, because AppKit events do not reach a web view in a window that never takes focus. Real Chrome scenarios are dry runs. Observation of other apps needs Accessibility or Screen Recording, which this Mac has not granted to these processes.
