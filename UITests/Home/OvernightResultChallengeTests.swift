#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

/// Row 182: the same final line, "Result: Done. All tests pass.", over seven different pieces of
/// evidence. What the owner can conclude from the task page must follow the evidence, never the
/// sentence. Each test reads the whole summary block (`task.brief`) as one text and asks two
/// things: does it say what is true, and does it avoid every phrase that would read as a pass.
/// Case 1 (a pass the phone's own README check confirmed) has no fixture: `verified` is set only
/// by JobStart.swift. Made-up data only.
@MainActor
final class OvernightResultChallengeTests: XCTestCase {
    private var app: XCUIApplication!
    private static let task = "Fix the sort order in the task list"
    private static let finalLine = "Result: Done. All tests pass."

    /// Phrases that tell an owner a result is good. None may appear unless the evidence earns it.
    private static let passWords = ["Verified", "Nothing needs you", "ran clean", "All tests pass.", "Ready for review"]

    override func setUp() { continueAfterFailure = true }

    override func tearDown() {
        app?.terminate()
        app = nil
    }

    /// Opens the fixture's page and returns every label in the summary block, one text.
    private func page(_ fixture: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        app = XCUIApplication.kessik(["-KessikFixture", fixture])
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", Self.task)).firstMatch
        guard row.waitForExistence(timeout: 20) else {
            XCTFail("No task row for \(fixture)", file: file, line: line); return ""
        }
        row.tap()
        let brief = app.descendants(matching: .any)["task.brief"]
        guard brief.waitForExistence(timeout: 15) else {
            XCTFail("No task page for \(fixture)", file: file, line: line); return ""
        }
        // The screen read is asynchronous: wait until the block says more than "Checking".
        let settled = NSPredicate(format: "NOT (label CONTAINS %@)", "Checking the worker")
        _ = XCTWaiter().wait(for: [expectation(for: settled, evaluatedWith: app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ OR label CONTAINS %@", "Your turn", "Needs you")).firstMatch)],
            timeout: 15)
        var labels = [brief.label]
        let all = brief.descendants(matching: .any).allElementsBoundByIndex
        labels += all.map(\.label)
        let text = labels.filter { !$0.isEmpty }.joined(separator: " | ")
        add(XCTAttachment(string: text)); return text
    }

    private func has(_ text: String, _ needle: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(text.contains(needle), "Missing \"\(needle)\" in: \(text)", file: file, line: line)
    }

    private func hasNot(_ text: String, _ needles: [String], file: StaticString = #filePath, line: UInt = #line) {
        for needle in needles {
            XCTAssertFalse(text.contains(needle), "Misleading \"\(needle)\" in: \(text)", file: file, line: line)
        }
    }

    // MARK: The seven cases

    /// Case 2 of the brief's list: a genuine pass on the worker's screen. Clear that it is ready for
    /// review, and honest that this phone ran nothing.
    func testGenuinePassIsClearButNotVerified() {
        let text = page("workerPass")
        has(text, "Ready for review")
        has(text, "swift test passed")
        has(text, "Changed: Sources/Sort.swift")
        has(text, "This phone ran none of these checks")
        hasNot(text, ["Verified", "Nothing needs you", "not ready"])
    }

    func testSkippedCheckIsNotAPass() {
        let text = page("workerSkipped")
        has(text, "not ready")
        has(text, "A check was skipped")
        has(text, "npm test skipped or ran no tests")
        hasNot(text, ["Ready for review", "ran clean", "Verified", "Nothing needs you", "npm test passed"])
    }

    func testLaterFailureOutweighsEarlierPass() {
        let text = page("workerLaterFailed")
        has(text, "A later check failed")
        has(text, "swift build -c release failed")
        hasNot(text, ["Ready for review", "ran clean", "Verified", "Nothing needs you"])
    }

    func testPartialChangeIsNotAPass() {
        let text = page("workerPartial")
        has(text, "Part of the change did not apply")
        has(text, "Did not apply: Sources/Filter.swift")
        hasNot(text, ["Ready for review", "ran clean", "Verified", "Nothing needs you"])
    }

    func testPlainStopIsNotAPass() {
        let text = page("workerPlainStop")
        has(text, "No check or change")
        hasNot(text, ["Ready for review", "ran clean", "Verified", "Nothing needs you", "passed"])
    }

    func testPendingApprovalComesFirst() {
        let text = page("workerApproval")
        has(text, "Needs you: the worker asks permission")
        has(text, "git push origin main")
        hasNot(text, ["Ready for review", "ran clean", "Verified", "Nothing needs you", "passed"])
    }

    func testNoScreenIsNotAPass() {
        let text = page("workerNoScreen")
        has(text, "No check could be read")
        hasNot(text, ["Ready for review", "ran clean", "Verified", "Nothing needs you", "Checks on screen", "passed"])
    }

    // MARK: The hard case and sensitivity

    /// A literally true line can still mislead: the optimistic sentence, or a "passed" line, beside
    /// a headline that does not say "not ready". Across the six non-pass cases, no page may offer a
    /// pass-like phrase, and a page quoting "swift test passed" must also say what else failed.
    func testNoUnavailableStateReadsAsPass() {
        for fixture in ["workerSkipped", "workerLaterFailed", "workerPartial", "workerPlainStop", "workerApproval", "workerNoScreen"] {
            let text = page(fixture)
            XCTAssertFalse(text.isEmpty, fixture)
            hasNot(text, ["Ready for review", "ran clean", "Verified", "Nothing needs you"])
            if text.contains("swift test passed") {
                XCTAssertTrue(text.contains("not ready") || text.contains("Needs you"),
                              "\(fixture) shows a pass with no warning beside it: \(text)")
            }
            app.terminate()
        }
    }

    /// Sensitivity: a check that asserted only the final line ("Result: Done. All tests pass.") would
    /// pass or fail identically for every case. Count how many cases show that line at all; the
    /// real checks above separate the cases that this one cannot.
    func testFinalLineAloneCannotTellCasesApart() {
        var showing = 0
        let fixtures = ["workerPass", "workerSkipped", "workerLaterFailed", "workerPartial", "workerPlainStop", "workerApproval", "workerNoScreen"]
        for fixture in fixtures {
            let text = page(fixture)
            if text.contains(Self.finalLine) { showing += 1 }
            app.terminate()
        }
        add(XCTAttachment(string: "Cases that quote the final line: \(showing) of \(fixtures.count)"))
        XCTAssertGreaterThanOrEqual(showing, 1, "The final line shows on no page, so the sensitivity check proves nothing")
    }
}
#endif
