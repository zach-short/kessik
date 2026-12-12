import XCTest

/// Every named state of Kessik Home: each one loads, and two entries show the same screen.
@MainActor
final class StateTests: XCTestCase {
    static let states: [UIState] = [
        UIState("emptyChat", shows: "Try asking"),
        UIState("shortChat", shows: "water the plants"),
        UIState("longChat", shows: "Line 20 of a long reply",
                // A finding for the app, not for the state: the one scroll to the end of a long
                // lazy chat does not always land at the same place.
                varies: "the chat's scroll to its newest message lands at more than one place"),
        UIState("geometryChat", shows: "A bubble of middle width"),
        UIState("thinking", shows: "The assistant is answering", moves: "the typing dots"),
        UIState("lateReply", shows: "One more thing", wait: 5),
        UIState("lateCard", shows: "Add a short hint under the add field",
                moves: "in some runs the icon of the card that arrives draws about a pixel off", wait: 5),
        UIState("longTasks", shows: "Sample task number"),
        UIState("waitingJob", shows: "Pick a color for the empty state"),
        UIState("jobsList", shows: "Sample job number"),
        UIState("jobsMany", shows: "Sample job number"),
        UIState("jobsSelect", shows: "1 selected"),
        UIState("handoffCard", shows: "Write a test for the empty state"),
        UIState("sessionsMany", shows: "task-1"),
        UIState("sessionsEmpty", shows: "Mac (LAN)"),
        UIState("settings", shows: "Appearance"),
        UIState("settingsPush", shows: "Cursor"),
        UIState("connectedAssistant", shows: "Connected to your Mac"),
        UIState("sampleMinimized", shows: "Add your Mac in Settings"),
        UIState("sampleSessions", shows: "site-build", moves: "the symbol of a Working session turns"),
        UIState("sampleTasks", shows: "What is on my calendar tomorrow"),
        UIState("sampleTasksEmpty", shows: "No tasks yet"),
        UIState("sampleProposed", shows: "Add a short hint under the add field"),
        UIState("sampleOpenTasks", shows: "Add a calm empty state", moves: "the ring of a Working task turns"),
        UIState("sampleThread", shows: "Add a calm empty state"),
        UIState("sampleAll", shows: "Add a calm empty state", moves: "the ring of a Working task turns"),
        UIState("sampleDone", shows: "Write the release notes"),
        UIState("sampleCapabilities", shows: "Reads your mail", moves: "the agent mark"),
    ]

    func testNamesMatchTheApp() throws { try checkNames(Self.states) }

    func testEachStateTwice() throws { try checkStates(Self.states) }
}
