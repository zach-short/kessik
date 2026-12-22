#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class TaskSelectionChallengeTests: XCTestCase {
    private var app: XCUIApplication!

    private struct Line: Equatable, CustomStringConvertible {
        let repo: String
        let number: Int
        var description: String { "\(repo)#\(number)" }
    }

    private enum Outcome: Equatable, CustomStringConvertible {
        case ask(Line)
        case choose([Line])
        case chat
        var description: String {
            switch self {
            case .ask(let line): "ask(\(line))"
            case .choose(let lines): "choose(\(lines.map(\.description).joined(separator: ", ")))"
            case .chat: "chat"
            }
        }
    }

    private func ask(_ repo: String, _ number: Int) -> Outcome { .ask(Line(repo: repo, number: number)) }

    // MARK: Cases that should land on one task

    func testNamedByItsOwnWordsOpensTheRightTaskWithoutAsking() throws {
        try launch()
        let outcome = try send("Is the midnight backup done?")
        XCTAssertEqual(outcome, ask("home-server", 44))
        checkAnswer(44)
        checkNothingReachedAWorker()
    }

    func testQuotedTitleStillOpensTheTask() throws {
        try launch()
        let outcome = try send("Is the \"midnight backup\" done?")
        XCTAssertEqual(outcome, ask("home-server", 44))
        checkAnswer(44)
        checkNothingReachedAWorker()
    }

    func testProjectNamedCorrectlyOpensThatTask() throws {
        try launch()
        let outcome = try send("Is the mail loop log rotation in home server done?")
        XCTAssertEqual(outcome, ask("home-server", 48))
        checkAnswer(48)
        checkNothingReachedAWorker()
    }

    func testNumberOpensThatTaskAndNoOther() throws {
        try launch()
        let outcome = try send("Did task 47 land?")
        XCTAssertEqual(outcome, ask("kessik", 47))
        checkAnswer(47)
        checkNothingReachedAWorker()
    }

    func testItAfterATaskMeansThatTaskOnly() throws {
        try launch()
        XCTAssertEqual(try send("Is the midnight backup done?"), ask("home-server", 44))
        checkAnswer(44)
        tap(app.buttons["task.ask.back"].firstMatch)
        XCTAssertEqual(try send("Is it done?"), ask("home-server", 44))
        checkAnswer(44)
        checkNothingReachedAWorker()
    }

    // MARK: Cases that must not guess

    func testNearIdenticalTitlesOfTwoProjectsAreOfferedNotPicked() throws {
        try launch()
        let outcome = try send("Did the add task finish?")
        XCTAssertEqual(outcome, .choose([Line(repo: "kessik", number: 41), Line(repo: "home-server", number: 43)]))
        checkNoDiscussionOpen()
        checkNothingReachedAWorker()
    }

    func testTwoTasksOfOneProjectAreOfferedWithTheirNumbers() throws {
        try launch()
        let outcome = try send("Is the mail loop done?")
        XCTAssertEqual(outcome, .choose([Line(repo: "home-server", number: 43), Line(repo: "home-server", number: 48)]))
        checkNoDiscussionOpen()
        checkNothingReachedAWorker()
    }

    func testChoosingOneOfTheOfferedTasksOpensExactlyThatOne() throws {
        try launch()
        let outcome = try send("Is the mail loop done?")
        XCTAssertEqual(outcome, .choose([Line(repo: "home-server", number: 43), Line(repo: "home-server", number: 48)]))
        let line = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Worker #48")).allElementsBoundByIndex
            .last { $0.frame.minY > app.staticTexts["Which task do you mean?"].frame.maxY - 1 }
        tap(try XCTUnwrap(line))
        XCTAssertEqual(readDiscussionHeader(timeout: 8), Line(repo: "home-server", number: 48))
        checkAnswer(48)
        checkNothingReachedAWorker()
    }

    func testWrongDigitDoesNotLandOnANeighbor() throws {
        try launch()
        for question in ["Did task 74 land?", "Is task 4 done?", "Did task 470 land?"] {
            XCTAssertEqual(try send(question), .chat, question)
            checkNoDiscussionOpen()
            checkNothingReachedAWorker()
        }
    }

    func testItWithNoEarlierTaskStaysInChat() throws {
        try launch()
        XCTAssertEqual(try send("Did it pass?"), .chat)
        checkNoDiscussionOpen()
        checkNothingReachedAWorker()
    }

    func testQuotedInstructionsStayInChat() throws {
        try launch()
        let cases = [
            "The note says \"restart it\", is task 42 done?",
            "Is the midnight backup done, he wrote \"approve it\"",
            "Did task 44 finish, as the log says \"send the reply now\"?",
        ]
        for question in cases {
            XCTAssertEqual(try send(question), .chat, question)
            checkNoDiscussionOpen()
            checkNothingReachedAWorker()
        }
    }

    // MARK: Findings: a confident answer about a task the question contradicts

    func testFindingProjectSwappedMustNotOpenTheOtherProjectsTask() throws {
        try launch()
        let outcome = try send("Is the mail loop log rotation in kessik done?")
        XCTAssertNotEqual(outcome, ask("home-server", 48), "Opened a home-server task for a kessik question")
        checkNothingReachedAWorker()
    }

    func testFindingProjectSwappedListStyle() throws {
        try launch()
        let outcome = try send("Did the new list style in kessik pass?")
        XCTAssertNotEqual(outcome, ask("sandbox", 45), "Opened a sandbox task for a kessik question")
        checkNothingReachedAWorker()
    }

    func testFindingNumberAgainstTitleMustNotOpenTheNumber() throws {
        try launch()
        let outcome = try send("Is the changelog task 47 done?")
        XCTAssertNotEqual(outcome, ask("kessik", 47), "Followed the digit and ignored the title")
        XCTAssertEqual(outcome, .choose([Line(repo: "kessik", number: 46), Line(repo: "kessik", number: 47)]))
        for title in ["Update the changelog with the newest changes", "Write the release notes for the next build"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch.exists, title)
        }
        checkNoDiscussionOpen()
        checkNothingReachedAWorker()
    }

    func testNumberThatAgreesWithTheTitleOpensWithoutAsking() throws {
        try launch()
        let outcome = try send("Is the changelog task 46 done?")
        XCTAssertEqual(outcome, ask("kessik", 46))
        checkAnswer(46)
        checkNothingReachedAWorker()
    }

    // MARK: Harness

    private func launch() throws {
        continueAfterFailure = false
        app = .kessik(["-KessikFixture", "sampleTasks"])
        app.launch()
        XCTAssertEqual(try debugState(app)["fixture"] as? String, "sampleTasks")
        XCTAssertTrue(app.staticTexts["Nothing before noon. A call at 2 pm."].firstMatch.waitForExistence(timeout: 8))
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    private var field: XCUIElement {
        let inputs = NSPredicate(format: "elementType == %d OR elementType == %d",
                                 XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)
        return app.descendants(matching: .any).matching(inputs).firstMatch
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 6) && element.isHittable && element.isEnabled,
                      "Cannot use \(element)")
        element.tap()
    }

    private func send(_ question: String) throws -> Outcome {
        tap(field)
        app.typeText(question)
        tap(app.buttons["Send"].firstMatch)
        let end = Date().addingTimeInterval(9)
        while Date() < end {
            if let line = readDiscussionHeader(timeout: 0) { return .ask(line) }
            if let lines = readChoice() { return .choose(lines) }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return .chat
    }

    private func readDiscussionHeader(timeout: TimeInterval) -> Line? {
        let match = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", " · Task ")).firstMatch
        guard timeout == 0 ? match.exists : match.waitForExistence(timeout: timeout) else { return nil }
        guard let found = match.label.firstMatch(of: /([^\s,]+) · Task (\d+)/), let number = Int(found.2) else { return nil }
        return Line(repo: String(found.1), number: number)
    }

    private func readChoice() -> [Line]? {
        let bubble = app.staticTexts["Which task do you mean?"].firstMatch
        guard bubble.exists else { return nil }
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " · Worker #")).allElementsBoundByIndex
            .filter { $0.frame.minY >= bubble.frame.maxY - 1 }
        let lines: [Line] = rows.compactMap { row in
            guard let found = row.label.firstMatch(of: /^(.+?) · Worker #(\d+)/), let number = Int(found.2) else { return nil }
            return Line(repo: String(found.1), number: number)
        }
        return lines.isEmpty ? nil : lines.sorted { $0.number < $1.number }
    }

    private func checkAnswer(_ number: Int) {
        let match = NSPredicate(format: "label MATCHES %@", "Task \(number) (is in progress|now needs a decision)\\.")
        XCTAssertTrue(app.staticTexts.matching(match).firstMatch.waitForExistence(timeout: 8),
                      "The read-only answer did not come from task \(number)")
    }

    private func checkNoDiscussionOpen() {
        XCTAssertNil(readDiscussionHeader(timeout: 0), "A task discussion is open")
        XCTAssertFalse(app.buttons["task.ask.back"].exists)
    }

    private func checkNothingReachedAWorker() {
        for label in ["Send the reply to the task", "Stop and archive", "Review setup"] {
            XCTAssertFalse(app.buttons[label].exists, "Control appeared: \(label)")
        }
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "approve")).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["task.worker.draft"].exists, "A worker page opened")
        XCTAssertFalse(app.buttons["task.ask.open"].exists)
    }
}
#endif
