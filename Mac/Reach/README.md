# Reach for Mac

Open [Reach.app](build/91503/Reach.app) on the Mini. The waveform in the menu bar shows or hides the request bar. Escape hides it while the bar has focus. The waveform inside the bar opens the workspace. Click Reach in the Dock to return to the bar.

To return to Chrome, type "Bring Chrome forward" and press Return. Click **Switch to Chrome**. Reach checks that the same running app came to the front and hides the bar on success. Chrome chooses the window. This command needs no snapshot. If you pinned a Chrome window, use the Raise button for that window instead. Chrome must already be running.

Start with synthetic output. Drag the next line onto the bar, over the waveform so the text field does not take the drop as typing.

~~~text
Error: listen EADDRINUSE 127.0.0.1:7300
~~~

Check the observation and possible cause. Choose **Draft for Claude**. Type "Actually, put it in ChatGPT instead." Press Return. Ask "Make that shorter." Choose **Guide in Chrome**. Review the public error code and example draft. **Place draft** writes to the local test field. Wait for **Verified** on the test page. If a check stops, inspect the field before trying again. The test page has no send button. It uses a synthetic example and keeps the original terminal text in Reach.

The compact text cursor button beside the window button can read selected test text. Select a few lines in iTerm2, summon Reach from the menu bar and click the text cursor. Review the text and click **Use selection**. If access or the control is unavailable, drag the lines onto the waveform or choose a test window. Chrome support is limited to selected static text. Text fields and most web pages will need the fallback.

Click the microphone to dictate on this Mac. A tentative interpretation can change while you speak. Stop, edit the words and press Return. The preview cannot run a request. For keyboard use, type directly in the bar.

Try "Stop. Wrong window." Drop a different line, such as "ModuleNotFoundError: No module named orchard". Ask "Continue where we left off." Check the new error, length and destination. A rejected source needs a replacement. If a resumed request needs another destination decision, make a new request with one app name. Recovery lasts for the current session.

For a local example without a drop, ask "What happened here?" and choose **Try a sample** in a fresh session. Switching to samples resets the workspace. A sample result always needs a separate check before you draw conclusions about a real failure. The [Mini handoff](MiniHandoff.md) explains what has been verified.

For a recording test, select Record and then Record Reach. Type "Note Review the export" and press Return. Click Stop recording. After the video check, click Show video. This uses only Reach and its own sample data.

## Place a test draft

Open the workspace with the request box empty. Click **Test handoff**. Check the failed line, highlighted guide and named field in offline Chrome. Click **Place draft** once. You can edit the result in the local test field. Close the test window to discard it. For a different reference, open **Choose a test guide** and select [Reporting-guide.txt](Checks/Reporting-guide.txt). Ask "Which check just failed? Use the matching guide entry and draft a concise question for Claude." See [From a failed check to an unsent draft](Journey.md) for the full path and the [earlier handoff](DailyHandoff.md) for the original measurements. All other destinations require manual transfer.

## Record one window

Type "record this" in Reach and press Return. Select one disposable test window in the system picker. The Record menu also starts this flow. For external video, use a single disposable window in iTerm2, Chrome, Claude or ChatGPT. Reach requires existing Accessibility access to check the front window and title. Keep the chosen app in front. Only use an isolated window with synthetic content. A recording follows that window, including any tab changes inside it. Keep all personal work outside it. If selection is unavailable, cancel. Only grant access if you choose to test this feature.

The floating Stop recording button ends capture. Stop in Reach also cancels a pending selection and clears the current result. Changing the front app asks Reach to stop recording. Allow the file check to finish before quitting. Video files stay in the Recordings folder beside the app. They have unique names. Reach checks for one video track, positive duration and no audio. It records no microphone input or system sound.

## Take notes and enter text

Type a test note and click Note. You can also drag selected test text onto the note area. Reach keeps the original in the current project until you quit or reset projects. Use the Notes menu to recall it. "Note this line" saves a search result. Screen text never becomes a request.

Choose Claude, ChatGPT or Chrome to prepare the text. "Enter in Claude: Review the export" prepares the words after the colon directly. "Omit line 2" changes the preview. "ChatGPT instead" redirects it. Review the text, then drag it yourself to an empty test field. A manual drop can go to any app that accepts text. Reach has no keyboard automation, submit action or clipboard management.

## Switch windows

Select "Change projects..." or "Use test files..." and name your projects. Separate additional names with commas. The sidebar keeps their notes, pins and snapshots separate. If you have more than two projects, use a name when you switch. Starting a new set clears existing notes, pins and snapshots.

"Pin test window..." needs existing Accessibility access. Switch to one disposable window in iTerm2, Chrome, Claude or ChatGPT. Click "Pin front window" on the floating panel. Repeat in the other project if needed. Ask "bring Cedar Chrome forward" using your own project name. Check the proposed window and click Raise. Reach holds a reference to that specific window and rechecks its title. A pin identifies one window. It cannot identify a tab or conversation within that window. A successful raise might leave keyboard focus elsewhere. Reach reports whether it verified foreground focus.

## Find a failed check

Ask "What went wrong in the build?" Then ask "What does the guide recommend?" Reach checks the selected terminal output and looks for the matching Chrome reference. A named lookup such as "What does Chrome say about Packaging?" searches Chrome directly. Check the cited source and quoted text. If several lines fit, choose a number or type the distinct part of the line. Try "Cedar instead" to repeat the lookup on another project. A draft stays in Reach for manual transfer unless you are in the separate offline Test handoff window.

See [Understanding local work](Questions.md) for the Mac and offline operator checks.

To use Harbor and Cedar, open Change projects and select Use samples. Select "Which check failed?" in the sample. Type "find the matching section", then "draft a question for Claude". To do all three at once, select the longer suggestion. Try "the other project", "leave out that line" and "ChatGPT instead". Stop in the workspace clears the result. Escape in the bar hides it. Both keep sources and saved notes.

For each project, load a UTF-8 text file or PNG under iTerm2 and Chrome. For example, give iTerm2 a line that says "FAIL Export index". Give Chrome a line that says "Export index" and a second line that describes the recovery step. Ask "Find the matching section and draft a question for Claude".

With disposable windows, the window button reads one iTerm2 or Chrome window through the system picker. Keep the source in front. Inspect the preview before clicking Use this snapshot. Use a test window with only synthetic content visible. Text recognition rejects chat windows as sources. A snapshot can miss a line or show old data. Choose the window again to refresh it. Selecting a result with several matches requires a line number. Identical lines require a narrower source.

## Earlier disposable Chrome demonstration

After building Reach, run this from the repository root on the mini.

~~~sh
bash Mac/Reach/target.sh "find the matching section"
~~~

This opens a fresh offline Chrome profile and the local [guide](Checks/target.html). The helper reads its headings and paragraphs and passes them with [synthetic terminal lines](Checks/terminal.txt) to Reach. It checks the URL, focus and text before marking a unique match. The mark should appear on "Export index". If the window has no focus, Reach leaves it alone. The helper has no access to the normal Chrome profile through its browser connection.

To try entry inside the isolated browser, close the first test window and run the next command. The local page shows the text and the proposed field. Select "Place in empty test draft" to insert the text. A change of focus cancels the proposal. This action is available only in the disposable page.

~~~sh
bash Mac/Reach/target.sh "Enter in Claude: Compare the two export counts."
~~~

To try the native flow, start a project in Reach. Load the synthetic terminal file under iTerm2. Use "Choose window..." for the disposable guide, or load a two-line guide file if the picker is unavailable. Try the long suggestion. Inspect the result. Drag the reviewed text to the empty Claude test field yourself. Check that the ChatGPT test field still contains "Keep this existing draft." A drop goes wherever you release the pointer. Reach cannot verify the destination of a manual drop. Never drop into a terminal. Close the test window to end the helper.

The request field supports normal Mac text editing. Reach requests microphone and speech access only when you click the microphone. Connect an audio input first. Click the microphone again if the system prompt took focus. Stop dictation, review the words and press Return. If local recognition is unavailable, type your request. Reach registers no global keyboard shortcut.

## Build and check

Run in the repository root on the mini. The standalone app needs macOS 26 or later and the Swift compiler. Checks also use installed Chrome and the existing Playwright and OpenCV environment used by the desktop study. No download or running model is required.

~~~sh
wk run --slot xcode -- bash Mac/Reach/build.sh
wk run --slot xcode -- bash Mac/Reach/verify.sh
~~~

The second command builds the app, renders two local documents in a temporary headless Chrome profile with IP networking denied and runs the offline checks. It never opens the personal browser profile. Logs and bitmaps stay under `Mac/Reach/build/91503`.

For a text-only replay, supply synthetic data on standard input. The result is a JSON list with a status and choices for each request. A window proposal has no effect in this mode.

~~~sh
Mac/Reach/build/91503/Reach.app/Contents/MacOS/Reach --json <<'JSON'
{"projects":[{"name":"River","terminal":["FAIL Export index"],"chrome":["Export index","Compare row counts."]}],"requests":["what failed?","find matching section","draft a ChatGPT handoff","stop"]}
JSON
~~~

## Mac client integration

The smallest integration is a command that opens this app. For an embedded view, include `Engine.swift`, `Question.swift` and `UI/` with the existing `Mac/WindowSearch.swift`. Give each window its own main-actor `Desk` and present `Workspace(desk:pinWindow:)`. Keep one system picker active at a time. Use the host panel in `Main.swift` for optional pins. Invalidate the desk and close its panel on dismissal. Both the Chrome reference and Test handoff require the standalone bundle with its Handoff resources and Reach executable. Open that bundle for this flow. Keep the app entry point and the test files out of the client target. No changes to the installed client or shared services are required.
