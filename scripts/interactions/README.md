# Reproduce a Home interaction

Use a disposable directory outside the input tree. Start in the private assignment folder. The patch adds tests and tools only. Keep the simulator, screenshots, trees and logs private. Use the dedicated iPhone 17 named kessik-05-interactions. The runner refuses a missing or ambiguous device.

For the partial snapshot, restore RemoteWire from the same revision. The full repository already has it. Supply the second argument to prepare.py only for the partial snapshot.

```sh
base=a4f62329c70e5092783ff13b60caf87acdffa33b
cp -R kessik input
(cd input && git apply --check ../interaction.patch && git apply ../interaction.patch)
mkdir support
git -C "$HOME/Developer/zach-short/kessik" archive "$base" Remote/Sources/RemoteWire | tar xf - -C support
tools=input/scripts/interactions
python3 "$tools/prepare.py" --stock original support/Remote/Sources/RemoteWire
python3 "$tools/prepare.py" prepared support/Remote/Sources/RemoteWire
"$tools/run" original minimum DeskInteractionTests/testOriginalReturn
```

Each run needs a new output name. The runner uses the shared Xcode slot and a private build directory. It preserves the test exit status. Open index.html in the run directory. Select a picture for full resolution or its caption for the element tree. The observations file has timestamps, frames, state and SHA-256 hashes. The result bundle holds the original XCTest attachments.

```sh
"$tools/run" prepared row DeskInteractionTests/testRow
"$tools/run" prepared return-trip DeskInteractionTests/testRoundTrip
"$tools/run" prepared worker DeskInteractionTests/testWorker
"$tools/run" prepared tail ZZChatEndTests
"$tools/run" prepared all-checks
```

The last command includes the original four-screen, review rejection, Drafts failure, refresh and account checks. Run WalkTests separately for the Home state inventory. The walk checks loading and saves pictures. It cannot confirm the result of a tap.

The adapter copies the source, adds synthetic data to the fixture factory and observes the current Chat instance, job list and sample close calls. It adds no routes. The parent source stays unchanged. Review the insertion points if the source changes. Use the prepared copy only for these tests. Its additional fixture is outside the original inventory. Run the original inventory check on the unmodified source.

The two workers deliberately share a number in different contexts. Worker 872 reviews row 143 in sample-app. Worker 143 repairs release notes in sample-site. A stale card for 315 has a different task from the current job. There is no job 999. Test mode has no Mac connection. These results cannot establish server behavior, authentication or a successful live stop.

A missing fixture, unreadable image or missing observation leaves the claim unverified. Inspect the pixels for any text recognition miss. A failed assertion needs review of its cause. This tool neither approves references nor controls merges.
