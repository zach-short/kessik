#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class ListReviewTests: XCTestCase {
    func testReviewSaved() throws { try review(saved: true) }
    func testReviewRejected() throws { try review(saved: false) }

    private func review(saved: Bool) throws {
        let scenario = saved ? "reviewSaved" : "reviewRejected"
        let app = XCUIApplication.kessik(["-KessikListRead", scenario])
        app.launch()
        defer { app.terminate() }

        let note = "Use the east entrance for deliveries."
        let subject = "Route changes for Saturday"

        func row(_ text: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }

        func label(_ text: String) -> XCUIElement {
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@ AND identifier != 'debug.state'", text))
                .firstMatch
        }

        let draft = row(subject)
        let meeting = row("Planning meeting for the spring trail survey")
        let proofs = row("Print proofs")
        let send = app.buttons["Send as good"].firstMatch
        let bar = app.navigationBars["Shadow drafts"]
        let learnedNotice = label("Saved for Sam Bell: " + note)
        let readNotice = label("Synthetic list read failed.")
        let writeNotice = label("Synthetic review rejected.")
        let staleNotice = label("may be out of date")
        let retryButton = app.buttons.matching(NSPredicate(format: "label IN %@", ["Retry", "Try again"])).firstMatch

        func rowsPresent() -> Bool {
            draft.exists && meeting.exists && proofs.exists
        }

        func correctMarks(afterRetry: Bool) -> Bool {
            guard rowsPresent() else { return false }
            let labels = [draft.label, meeting.label, proofs.label]
            return labels.map { $0.contains("Marked good") } == [afterRetry, false, true]
                && !labels.contains { $0.contains("Marked bad") }
        }

        func twoToReview() -> Bool {
            app.staticTexts["2"].exists && app.staticTexts["drafts to review"].exists
        }

        func openDraft() -> Bool {
            guard draft.exists && draft.isHittable else { return false }
            draft.tap()
            return send.waitForExistence(timeout: 10) && app.staticTexts[subject].exists
                && !label("Sent as good.").exists
        }

        // Keep the drag inside the review sheet, above the software keyboard.
        func reveal(_ element: XCUIElement) -> Bool {
            for _ in 0..<3 {
                if element.exists && element.isHittable { return true }
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.53))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.21))
                start.press(forDuration: 0.1, thenDragTo: end)
            }
            return element.exists && element.isHittable
        }

        let page = bar.waitForExistence(timeout: 15)
        let beforeRows = draft.waitForExistence(timeout: 10) && rowsPresent()
        let beforeTwo = twoToReview()
        let beforeMarks = correctMarks(afterRetry: false)
        keepScreenshot("\(scenario)-before")
        XCTAssertTrue(page && beforeRows && beforeTwo && beforeMarks, "Unexpected Drafts input")
        XCTAssertFalse(learnedNotice.exists || readNotice.exists || writeNotice.exists)
        guard page && beforeRows else { return }

        let opened = openDraft()
        keepScreenshot("\(scenario)-opened")
        XCTAssertTrue(opened, "Review draft 31")
        guard opened else { return }

        let wrong = app.switches["The class was wrong"].firstMatch
        let classOK = wrong.exists && wrong.value as? String == "0"
        XCTAssertTrue(classOK, "Expected the wrong-class switch off")
        // The vertical field can appear as a text view. Keep the query stable as the hint disappears.
        let fields = app.descendants(matching: .any).matching(NSPredicate(
            format: "(elementType == %d OR elementType == %d) AND label != %@ AND placeholderValue != %@",
            XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue, "Message", "Message"))
        let field = fields.firstMatch
        guard reveal(field) else {
            keepScreenshot("\(scenario)-missing-field")
            return XCTFail("Missing sender note field")
        }
        field.tap()
        field.typeText(note)
        let typed = field.value as? String == note
        keepScreenshot("\(scenario)-typed")
        XCTAssertTrue(typed, "Sender note differs")
        guard classOK && typed else { return }
        guard reveal(send) else {
            keepScreenshot("\(scenario)-missing-send")
            return XCTFail("Cannot reach Send as good")
        }
        send.tap()

        let expected = saved ? readNotice : writeNotice
        let reached = expected.waitForExistence(timeout: 15)
        let readError = readNotice.exists
        let writeError = writeNotice.exists
        let rows = rowsPresent()
        let two = twoToReview()
        let marks = correctMarks(afterRetry: false)
        let learned = learnedNotice.exists
        let stale = staleNotice.exists
        let retry = retryButton.exists
        let retryEnabled = retry && retryButton.isEnabled && retryButton.isHittable
        let returned = bar.exists && !send.exists
        keepScreenshot("\(scenario)-result")
        XCTAssertTrue(reached && returned, "Missing review result")
        XCTAssertEqual(readError, saved)
        XCTAssertEqual(writeError, !saved)
        XCTAssertTrue(rows && two && marks, "The list changed before a successful read")
        XCTAssertEqual(learned, saved)

        var tapped = false
        var reopened = false
        var recoveredRows = false
        var recoveredOne = false
        var recoveredMarks = false
        var recoveredLearned = false
        var cleared = false
        if saved && reached && returned && retryEnabled {
            retryButton.tap()
            tapped = true
            recoveredOne = app.staticTexts["draft to review"].waitForExistence(timeout: 15)
                && app.staticTexts["1"].exists && !twoToReview()
            recoveredRows = rowsPresent()
            recoveredMarks = correctMarks(afterRetry: true)
            recoveredLearned = learnedNotice.exists
            cleared = !staleNotice.exists && !readNotice.exists && !writeNotice.exists && !retryButton.exists
            keepScreenshot("\(scenario)-recovered")
            XCTAssertTrue(recoveredRows && recoveredOne && recoveredMarks && recoveredLearned && cleared)
        } else if !saved {
            reopened = openDraft()
            keepScreenshot("\(scenario)-reopened")
            XCTAssertTrue(reopened, "Rejected review did not reopen")
            XCTAssertFalse(retry || stale)
        }

        let fixture = try XCTUnwrap(debugState(app)["fixture"] as? String)
        let observation: [String: Any] = [
            "scenario": scenario, "fixture": fixture, "page": page && returned,
            "beforeRows": beforeRows, "beforeTwo": beforeTwo, "beforeMarks": beforeMarks,
            "opened": opened, "typed": typed, "classOK": classOK,
            "readError": readError, "writeError": writeError, "rows": rows, "two": two, "marks": marks,
            "learned": learned, "stale": stale, "retry": retry, "retryEnabled": retryEnabled,
            "tapped": tapped, "reopened": reopened, "recoveredRows": recoveredRows,
            "recoveredOne": recoveredOne, "recoveredMarks": recoveredMarks,
            "recoveredLearned": recoveredLearned, "cleared": cleared
        ]
        let data = try JSONSerialization.data(withJSONObject: observation, options: .sortedKeys)
        let json = String(decoding: data, as: UTF8.self)
        print("LIST_REVIEW \(json)")
        let attachment = XCTAttachment(string: json)
        attachment.name = "list-review-\(scenario)"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(fixture, scenario + "-list-mark" + (saved ? "-list" : "") + (tapped ? "-list" : ""))
    }
}
#endif
