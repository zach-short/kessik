import XCTest

/// Every named state of Kessik Home: each one loads, and two entries show the same screen.
@MainActor
final class StateTests: XCTestCase {
    static let states: [UIState] = [
        UIState("emptyChat", shows: "Try asking"),
        UIState("shortChat", shows: "water the plants"),
        UIState("longChat", shows: "Message 150."),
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
        UIState("workerPass", shows: "Fix the sort order in the task list"),
        UIState("workerSkipped", shows: "Fix the sort order in the task list"),
        UIState("workerLaterFailed", shows: "Fix the sort order in the task list"),
        UIState("workerPartial", shows: "Fix the sort order in the task list"),
        UIState("workerPlainStop", shows: "Fix the sort order in the task list"),
        UIState("workerApproval", shows: "Fix the sort order in the task list"),
        UIState("workerNoScreen", shows: "Fix the sort order in the task list"),
        UIState("chatSuggestions", shows: "Open task #91"),
        UIState("chatSuggestionDrafts", shows: "Open Drafts"),
        UIState("sameTitleTasks", shows: "Archived task #93"),
        // Already fixtures at main (used by PreviewTests), listed so the names match.
        UIState("drawerPages", shows: "What is on my calendar tomorrow"),
        UIState("liveChatTask", shows: "Check the layout", varies: "the task changes state every 3 seconds"),
    ]

    // Two identical pictures can still hide the last message behind the composer.
    func testLongChatEndsAboveComposer() throws {
        let state = try XCTUnwrap(Self.states.first { $0.name == "longChat" })
        let app = XCUIApplication.kessik(["-KessikFixture", state.name])
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(try waitForState(state, in: app).still)
        let message = app.staticTexts[state.shows].firstMatch
        let send = app.buttons["Send"].firstMatch
        XCTAssertTrue(message.exists)
        XCTAssertTrue(send.exists)
        XCTAssertGreaterThan(message.frame.minY, app.frame.minY)
        // The label frame excludes the eight points of padding inside the bubble.
        XCTAssertLessThan(message.frame.maxY + 8, send.frame.minY)
    }

    func testNamesMatchTheApp() throws { try checkNames(Self.states) }

    func testEachStateTwice() throws { try checkStates(Self.states) }
}

extension StateTests {
    func testChatTasksRoundTrip() {
        let app = XCUIApplication.kessik(["-KessikFixture", "longChat", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let last = app.staticTexts["Message 150."].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 10))
        for _ in 0..<2 {
            app.buttons["Tasks"].firstMatch.tap()
            XCTAssertTrue(app.buttons["New note"].firstMatch.waitForExistence(timeout: 3))
            app.buttons["Chat"].firstMatch.tap()
            XCTAssertTrue(last.waitForExistence(timeout: 3))
            XCTAssertTrue(last.isHittable)
        }
    }
}
