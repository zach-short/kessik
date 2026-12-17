# What the checks cover

The frozen [check plan](Protocol.md) predates the first build. No optional timing search ran. The app reads the current request and synthetic sources. The check executable holds the expected result. All checks are local. There was no model call, speech capture, external submission or comparison with Skydive.

The first command-line build took 106.67 seconds with 101.1 seconds in the shared slot queue. The first six synthetic turns took 141 ms including launch. A second launch and two turns took 14 ms. There was no UI in those runs. Two later builds failed before testing, first on menu setup and then on capture closure syntax. The waits were 246.9 and 28.5 seconds. The next verification waited 147 seconds and finished in 185.94 seconds including that wait.

## Initial checks

The first passing verification ran the native checks twice in separate processes. The first bitmap and checked single-request answer took 69.54 and 59.96 ms. Initializing AppKit separately took 48.97 and 44.20 ms. The first existing preview OCR call took 26,186.53 ms. The next process took 105.36 ms on its first call. Both paths use the same recognizer. Neither figure predicts cold latency for Reach. The initial transparent bitmaps needed a window background for reliable viewing. The final check includes that background and reads the visible draft text back separately.

## Scope

The screenshot test used installed headless Chrome, a private profile, two offline pages with the same title and different positions, and real Vision recognition. The preview and Reach used independent snapshots of the same pixels. The original preview went first on one layout and second on the other. The comparison ends at the correct line and checked coordinates. It does not show an advantage for either reader. The previous desktop study changed bookmarks. It did not perform this workflow.

Synthetic terminal lines stand in for iTerm2. The two native projects use identical source titles. The alternate workflow submits a failure question, a guide lookup and a draft request separately. It uses the same renderer after each step. This measures software work only. It excludes human review, time between requests, choosing windows, manual drops and screen refresh. The outcome is a checked, local, unsent draft. The renderer creates a new hosting view for each turn. Its bitmap timing cannot establish physical display latency.

The negative control changes only the draft destination. The full-state check rejects it even when every word matches. Other checks cover stale choices, identical lines, missing matches, conflicting destinations, embedded instructions, focus loss and late delivery. A paused decoder returns just as the main actor receives Stop, loses focus or handles a replacement request. Each test waits at least 25 ms after release to look for a late result. Stop means invalidating the result. Recognition can finish in the background. The six additional states in Checks/novel.py used new wording after the first CLI build. They are now regression cases.

No live iTerm2, Claude or ChatGPT window was designated. The actual picker, raised window, keyboard focus, voice entry, manual drop and app response to a real intervention remain unverified. The checks do not establish live writing safety. There is no automatic write path. Detection of instruction-like text is conservative and incomplete. Review every draft. Changed tabs with the same title can look identical. A snapshot only describes the selected instant.

## Video and note checks

The first version of the extended check found a red frame at the 360 ms test point. It had requested the color change after 400 ms of wall time. The saved movie was 797 ms long. An independent OpenCV read of all seven encoded frames showed six red frames and a blue last frame at 378 ms of movie time. The early sample could not test the final state. The revised check compares the first and last decoded colors. The original failure remains in the first-video log. The first run took 306.18 seconds, including 296 seconds in the shared queue.

The movie check orders its own nonactivating panel behind other windows, outside the visible area. It obtains that window by process and window number. The start measurement ends when the recording delegate reports success. Stop includes finalization, opening the file and checking tracks and duration. The test polls at 20 ms intervals. It decodes the two colors after timing. It cannot measure the exact last captured pixel or a physical click.

The local Chrome entry test presents the proposed destination and text in two mock chat fields. One starts occupied. Its checks cover explicit Stop, simulated blur, a competing edit, a nonempty destination and a single insertion with a repeated click attempt. The fields have no form or send action. This is a real browser with substitute fields.

## Frozen product results

The final verification took 23.53 seconds including a 2.5 second wait. Both processes completed with zero misses. All six additional states and all five browser entry checks passed. The Chrome page retained the occupied draft and accepted the reviewed text once in the empty field. No test sent a message. The command-line process reported no existing Accessibility trust.

Values below are milliseconds for the two runs. Cold means the first request after initializing AppKit. The three-request path started after the first combined request. Each warm median covers seven turns per path. All values use the final interface, including recording and note controls.

| Measurement | Run 1 | Run 2 |
|---|---:|---:|
| AppKit setup | 49.67 | 46.36 |
| First combined action / rendered / checked | 1.71 / 99.90 / 99.92 | 1.45 / 84.31 / 84.32 |
| Warm combined action / rendered / checked medians | 0.116 / 39.30 / 39.31 | 0.118 / 40.06 / 40.07 |
| Warm combined checked maximum | 41.35 | 43.92 |
| Warm three requests checked median / maximum | 115.25 / 129.01 | 113.41 / 127.07 |
| Stop at decoder release | 0.017 | 0.018 |
| Note to rendered entry preview | 42.51 | 53.76 |
| Video start / stop through file check | 97.00 / 21.34 | 96.38 / 20.88 |
| Existing preview lookup on both layouts | 117.41 / 48.82 | 106.91 / 51.63 |
| Reach lookup on both layouts | 49.71 / 52.60 | 55.78 / 56.33 |

Preparing the two Chrome images took 707 ms including teardown. The separate live headless browser check took 523 ms to prepare, 18 ms to find and verify the line and 898 ms total including entry checks and cleanup. Local run logs are under build/91503. The app does no automatic entry into a live chat. Its manual drag has no measured completion time.

The later video checks exposed a seek that returned the first frame twice, a check compilation error, a shell quoting error, three missing starts and a log parser that mistook a timing label for a file name. An offscreen window reported zero size. Reach now uses its own window dimensions when recording itself. The test uses the original red panel because a temporary system red variant exceeded the blue threshold. The final check decodes every frame in order. Both recordings changed from red to blue. Earlier runs waited up to 19 minutes 16 seconds for the shared slot. No speedup against another product or limit on further improvement is established.
