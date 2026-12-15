#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest
import Vision

@MainActor
final class TaskAskInteractionTests: XCTestCase {
    private var app: XCUIApplication!
    private let first = "Task 1 is in progress."
    private let second = "Task 1 now needs a decision."

    func testFollowUpAfterLostReplyAndTaskSwitch() throws {
        continueAfterFailure = false
        app = .kessik(["-KessikFixture", "jobsList", "-KessikAskLostReply"])
        app.launch()
        defer { app.terminate() }
        XCTAssertEqual(try debugState(app)["fixture"] as? String, "jobsList")

        open(1)
        ask("How is it going?")
        // The mini saved the answer but the phone did not receive it.
        tap(app.buttons["task.ask.retry"].firstMatch)
        checkVisible(first)
        XCTAssertFalse(app.staticTexts[second].exists, "Retry created a second turn")
        ask("And now?")
        checkVisible(second)
        let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        photo.name = "Task conversation after recovery"
        photo.lifetime = .keepAlways
        add(photo)
        close()

        // Both tasks have the same project. The project cannot serve as the history key.
        open(4)
        checkVisible("Task 4 needs your input.")
        XCTAssertFalse(app.staticTexts[first].exists)
        XCTAssertFalse(app.staticTexts[second].exists)
        close()

        open(1)
        checkVisible(second)
        XCTAssertFalse(app.staticTexts["Task 4 needs your input."].exists)
        for text in ["How is it going?", first, "And now?", second] {
            XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", text)).count, 1,
                           "Missing or duplicated history: \(text)")
        }
    }

    func testNamedQuestionFromMainChat() throws {
        continueAfterFailure = false
        app = .kessik(["-KessikFixture", "sampleTasks"])
        app.launch()
        defer { app.terminate() }
        XCTAssertEqual(try debugState(app)["fixture"] as? String, "sampleTasks")
        let previous = app.staticTexts["Nothing before noon. A call at 2 pm."].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 6))

        // Two tasks belong to the same project. The most recent card names a third task.
        let question = "Does task 42 need me?"
        ask(question)
        checkVisible("Task 42 is in progress.")
        let title = app.staticTexts["Fix the spacing of the chat composer at large text sizes"].firstMatch
        XCTAssertTrue(title.exists)
        XCTAssertTrue(app.staticTexts[question].exists)
        XCTAssertFalse(app.buttons["Stop and archive"].exists)
        XCTAssertFalse(app.buttons["Send the reply to the task"].exists)

        // Inspect this worker without sending it the assistant draft or opening a second conversation.
        let followUp = "What about now?"
        tap(field)
        app.typeText(followUp)
        XCTAssertEqual(field.value as? String, followUp)
        let activity = app.buttons["task.ask.activity"].firstMatch
        tap(activity)
        let busy = app.staticTexts["The worker is busy. You can send this draft when the worker pauses."].firstMatch
        XCTAssertTrue(busy.waitForExistence(timeout: 6))
        try checkActivityText("Fix the spacing of the chat composer at large text sizes")
        XCTAssertFalse(app.buttons["task.ask.open"].exists)
        XCTAssertFalse(app.buttons["Send the reply to the task"].exists)
        XCTAssertFalse(app.buttons["Stop and archive"].exists)
        let workerDraft = app.descendants(matching: .any)["task.worker.draft"].firstMatch
        tap(workerDraft)
        XCTAssertNotEqual(workerDraft.value as? String, followUp, "Copied a private question into the worker draft")
        app.typeText("Separate draft")
        XCTAssertEqual(workerDraft.value as? String, "Separate draft")

        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(activity.waitForExistence(timeout: 6))
        checkVisible("Task 42 is in progress.")
        XCTAssertEqual(field.value as? String, followUp)
        XCTAssertFalse(app.staticTexts["Task 42 now needs a decision."].exists, "Visit sent a second question")
        tap(app.buttons["Send"].firstMatch)
        checkVisible("Task 42 now needs a decision.")
        XCTAssertTrue(app.staticTexts[followUp].exists)
        tap(app.buttons["task.ask.back"].firstMatch)
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts[question].exists, "The task question also appeared in main chat")
        XCTAssertFalse(app.buttons["Stop and archive"].exists)
    }

    func testWaitingWorkerQuestionFromMainChat() throws {
        continueAfterFailure = false
        app = .kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewQuestions"])
        app.launch()
        defer { app.terminate() }
        XCTAssertEqual(try debugState(app)["fixture"] as? String, "sampleTasks")
        let previous = app.staticTexts["Nothing before noon. A call at 2 pm."].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
        ask("Does task 46 need me?")
        let activity = app.buttons["task.ask.activity"].firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 6))
        let question = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
                                                          "Which changes should I include?")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 6) && question.isHittable)
        for choice in ["Only public changes", "All merged changes", "Choose a different range"] {
            let match = NSPredicate(format: "label CONTAINS %@", choice)
            XCTAssertTrue(app.staticTexts.matching(match).firstMatch.waitForExistence(timeout: 6), choice)
            XCTAssertFalse(app.buttons.matching(match).firstMatch.exists, "Choice can act from Chat: \(choice)")
        }
        XCTAssertFalse(app.buttons["Send the reply to the task"].exists)
        XCTAssertFalse(app.buttons["Review setup"].exists)

        // The setup prompt belongs to the worker. Read it without approving or replying.
        tap(activity)
        let setup = app.buttons["Review setup"].firstMatch
        XCTAssertTrue(setup.waitForExistence(timeout: 6) && setup.isHittable)
        try checkActivityText("Which changes should I include?")
        XCTAssertFalse(app.buttons["task.ask.open"].exists)
        XCTAssertFalse(app.buttons["Send the reply to the task"].exists)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(activity.waitForExistence(timeout: 6))
        XCTAssertTrue(question.waitForExistence(timeout: 6))
        tap(app.buttons["task.ask.back"].firstMatch)
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
    }

    // The conversation and its activity page contain the same selectable text.
    // The first accessibility match can belong to the covered conversation.
    private func checkActivityText(_ expected: String) throws {
        let shot = XCUIScreen.main.screenshot()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: XCTUnwrap(shot.image.cgImage), options: [:]).perform([request])
        let words = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertTrue(words.contains(expected), "Expected \(expected) on the task page. Saw \(words)")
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

    private func open(_ number: Int) {
        let title = "Sample job number \(number): make one small change and check it"
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch)
        tap(app.buttons["task.ask.open"].firstMatch)
        XCTAssertFalse(app.buttons["task.ask.activity"].exists)
        XCTAssertTrue(field.waitForExistence(timeout: 6) && field.isHittable)
    }

    private func ask(_ question: String) {
        tap(field)
        app.typeText(question)
        XCTAssertEqual(field.value as? String, question)
        tap(app.buttons["Send"].firstMatch)
    }

    private func checkVisible(_ text: String) {
        let answer = app.staticTexts[text].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 6) && answer.isHittable)
        XCTAssertLessThan(answer.frame.maxY, field.frame.minY, "Composer hides the latest answer")
    }

    private func close() {
        tap(app.buttons["task.ask.back"].firstMatch)
        XCTAssertTrue(app.buttons["task.ask.open"].firstMatch.waitForExistence(timeout: 6))
        tap(app.buttons["Back"].firstMatch)
    }
}
#endif
