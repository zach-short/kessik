#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest
import Vision

@MainActor
final class DeskInteractionTests: XCTestCase {
    private var app: XCUIApplication!
    private let task = "Review board row 143 for duplicate invoice retries"
    private let last = "Keep the invoice history."
    private var field: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "elementType == %d OR elementType == %d",
            XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)).firstMatch
    }
    private var send: XCUIElement { app.buttons["Send"].firstMatch }
    private var keyboard: XCUIElement { app.keyboards.firstMatch }
    private func button(_ words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func start(_ scenario: String = "dispatchDesk", large: Bool = false) throws {
        continueAfterFailure = false
        var args = [scenario == "reviewRejected" ? "-KessikListRead" : "-KessikFixture", scenario]
        if large { args += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        app = .kessik(args)
        app.launch()
        let state = try debugState(app)
        let fixture = state["fixture"] as? String
        if large {
            guard state["size"] != nil else {
                app.terminate()
                throw XCTSkip("UNVERIFIED type size. Use the disposable fixture adapter")
            }
            XCTAssertEqual(state["size"] as? String, "UICTContentSizeCategoryAccessibilityL", "UNVERIFIED large text")
        }
        guard fixture?.hasPrefix(scenario) == true else {
            app.terminate()
            throw XCTSkip("UNVERIFIED: run the disposable fixture adapter for \(scenario)")
        }
    }

    private func record(_ step: String, _ elements: [XCUIElement]) throws -> XCUIScreenshot {
        let shot = XCUIScreen.main.screenshot()
        let photo = XCTAttachment(screenshot: shot)
        photo.name = step
        photo.lifetime = .keepAlways
        add(photo)
        let frames = elements.map { $0.exists ? "\($0.label) \($0.frame) hit=\($0.isHittable)" : "absent" }
        let state = app.otherElements["debug.state"].value as? String ?? "UNVERIFIED"
        report("DESK \(step) \(Date().timeIntervalSince1970) \(frames) \(state)", in: self)
        if let path = ProcessInfo.processInfo.environment["INTERACTION_OUT"] {
            let file = URL(fileURLWithPath: path).appendingPathComponent("\(name)-\(step)")
            try shot.pngRepresentation.write(to: file.appendingPathExtension("png"))
            try app.debugDescription.write(to: file.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
        }
        return shot
    }

    private func visible(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        let rect = element.frame
        return !rect.isEmpty && app.frame.contains(rect) && rect.minY >= Picture.statusBar
            && (!keyboard.exists || rect.maxY <= keyboard.frame.minY) && element.isHittable
    }

    // A coordinate tap cannot silently scroll the target into view.
    private func tap(_ element: XCUIElement, _ step: String) throws {
        if !element.exists { _ = element.waitForExistence(timeout: 4) }
        _ = try record(step, [element])
        XCTAssertTrue(visible(element) && element.isEnabled, "\(step): inaccessible tap target")
        let r = element.frame
        let x = element.elementType == .switch ? r.maxX - 25 : r.midX
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: r.midY)).tap()
    }

    private func type(_ text: String) throws {
        try tap(field, "focus-" + text)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "Software keyboard missing")
        app.typeText(text)
        _ = try record("typed-" + text, [field, send, keyboard])
        XCTAssertEqual(field.value as? String, text)
        XCTAssertTrue(send.isEnabled)
    }

    @discardableResult
    private func checkTail(_ step: String, message: String? = nil) throws -> CGFloat {
        let tail = app.staticTexts[message ?? last].firstMatch
        _ = tail.waitForExistence(timeout: 4)
        _ = try record(step, [tail, send, field, keyboard])
        XCTAssertTrue(tail.exists && !tail.frame.isEmpty && send.exists && field.exists, "UNVERIFIED missing tail or composer")
        let gap = min(field.frame.minY, send.frame.minY) - tail.frame.maxY - 8
        // Keep checking recovery even if the return frame is already bad.
        let returning = step.hasPrefix("returned")
        if returning { continueAfterFailure = true }
        XCTAssertTrue(visible(tail), "\(step): cannot reach final message")
        if returning { continueAfterFailure = false } else { XCTAssertGreaterThan(gap, 0, step) }
        return gap
    }

    private func checkQuietReturn(_ gap: CGFloat, _ still: CGFloat) {
        // Quiet uses 11 points of owner bubble padding. Retain the original
        // eight-point measurement for comparison with the earlier runs.
        XCTAssertEqual(gap, still, accuracy: 1, "The last message moved after the return")
        XCTAssertGreaterThan(min(gap, still), 3, "Quiet bubble intersects the composer")
    }

    func testRoundTrip() throws {
        try start()
        defer { app.terminate() }
        let identity = try XCTUnwrap(debugState(app)["conversation"] as? String)
        XCTAssertFalse(identity.isEmpty)
        try type("Check")
        try checkTail("keyboard")
        try tap(app.buttons["Tasks"].firstMatch, "switch")
        let row = button("Review board row 143")
        XCTAssertTrue(row.waitForExistence(timeout: 4) && row.label.contains("Needs input"))
        try tap(row, "waiting")
        try activity()
        try tap(app.buttons["Chat"].firstMatch, "return")
        let gap = try checkTail("returned")
        let still = try checkTail("returnedAgain")
        XCTAssertEqual(try debugState(app)["conversation"] as? String, identity)
        XCTAssertEqual(field.value as? String, "Check")
        try tap(field, "refocus")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        app.typeText(" again")
        _ = try record("continued", [field, send])
        XCTAssertEqual(field.value as? String, "Check again")
        XCTAssertTrue(visible(send) && send.isEnabled)
        try checkTail("recovered")
        checkQuietReturn(gap, still)
        XCTAssertGreaterThan(min(gap, still), 0, "Return from activity obscured last bubble, gaps \(gap), \(still) pt")
    }

    func testDelayedReplyAboveComposer() throws {
        try start("lateReply")
        defer { app.terminate() }
        let reply = "One more thing: the draft is ready to read."
        XCTAssertTrue(app.staticTexts[reply].firstMatch.waitForExistence(timeout: 10))
        let first = try checkTail("delayed", message: reply)
        let still = try checkTail("delayedAgain", message: reply)
        XCTAssertEqual(first, still, accuracy: 1)
    }

    func testReadingHistoryAfterTasks() throws {
        try start("longChat")
        defer { app.terminate() }
        let end = app.staticTexts["Message 150."].firstMatch
        let jump = app.buttons["Jump to latest message"].firstMatch
        XCTAssertTrue(end.wait(for: \.isHittable, toEqual: true, timeout: 10))
        app.scrollPageUp()
        app.scrollPageUp()
        XCTAssertTrue(jump.waitForExistence(timeout: 4))
        XCTAssertFalse(end.isHittable)
        _ = try record("history", [jump, send])
        let top = app.buttons["Tasks"].firstMatch.frame.maxY
        let bottom = send.frame.minY
        let rows = elements(of: app).filter {
            $0.text.contains("StaticText,") && $0.frame.count == 4
                && $0.frame[1] > top && $0.frame[1] + $0.frame[3] < bottom
        }
        XCTAssertFalse(rows.isEmpty, "Missing visible history rows")
        try tap(app.buttons["Tasks"].firstMatch, "switch")
        XCTAssertTrue(app.buttons["New note"].firstMatch.waitForExistence(timeout: 4))
        try tap(app.buttons["Chat"].firstMatch, "return")
        for step in ["historyReturn", "historyAgain"] {
            _ = try record(step, [jump, send])
            let current = elements(of: app)
            for row in rows {
                XCTAssertTrue(current.contains(where: row.matches), "Moved or missing row: \(row.line)")
            }
            XCTAssertTrue(visible(jump))
            XCTAssertFalse(end.isHittable)
        }
        try tap(jump, "latest")
        try checkTail("afterJump", message: "Message 150.")
    }

    private func returnWithDraft() throws -> (CGFloat, CGFloat) {
        try type("Check")
        try checkTail("keyboard", message: "Message 150.")
        try tap(app.buttons["Tasks"].firstMatch, "switch")
        XCTAssertTrue(app.buttons["New note"].firstMatch.waitForExistence(timeout: 4))
        try tap(app.buttons["Chat"].firstMatch, "return")
        let gap = try checkTail("returned", message: "Message 150.")
        let still = try checkTail("returnedAgain", message: "Message 150.")
        XCTAssertEqual(field.value as? String, "Check")
        return (gap, still)
    }

    // Isolate the state before any new keyboard event can repair the layout.
    func testReturnBeforeRefocus() throws {
        try start("longChat")
        defer { app.terminate() }
        let (gap, still) = try returnWithDraft()
        checkQuietReturn(gap, still)
        XCTAssertTrue(visible(send) && send.isEnabled)
    }

    func testOriginalReturn() throws {
        try start("longChat")
        defer { app.terminate() }
        let (gap, still) = try returnWithDraft()
        try tap(field, "refocus")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        app.typeText(" again")
        try checkTail("recovered", message: "Message 150.")
        XCTAssertEqual(field.value as? String, "Check again")
        checkQuietReturn(gap, still)
        XCTAssertGreaterThan(min(gap, still), 0, "Return from Tasks obscured Message 150., gaps \(gap), \(still) pt")
    }

    private func activity() throws {
        let detail = app.staticTexts[task].firstMatch
        let back = app.buttons["Back"].firstMatch
        _ = back.waitForExistence(timeout: 5)
        let project = app.buttons["Edit project appearance"].firstMatch
        _ = try record("activity", [detail, project, back])
        XCTAssertTrue(visible(detail), "Wrong or obscured task in activity")
        XCTAssertEqual(project.value as? String, "sample-app")
        try tap(back, "back")
        XCTAssertTrue(button("Review board row 143").waitForExistence(timeout: 4))
        XCTAssertFalse(back.exists)
    }

    func testArchive() throws {
        try start("jobsList")
        defer { app.terminate() }
        let options = app.buttons["Task options"].firstMatch
        let search = app.buttons["Search tasks"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5) && search.exists)
        let overlap = options.frame.intersection(search.frame)
        _ = try record("toolbar", [options, search])
        try tap(options, "options")
        let archive = app.buttons["Archived tasks"].firstMatch
        _ = archive.waitForExistence(timeout: 3)
        _ = try record("menu", [archive])
        if archive.exists {
            try tap(archive, "archive")
            let title = app.navigationBars["Archived tasks"].firstMatch
            _ = title.waitForExistence(timeout: 4)
            _ = try record("destination", [title])
            XCTAssertTrue(title.exists && !button("Sample job number").exists, "Wrong archive destination")
        } else {
            XCTFail("Center of Task options did not open archive menu, overlap \(overlap)")
        }
        XCTAssertTrue(overlap.isEmpty, "Search covers \(overlap) of Task options despite a working center")
    }

    func testWaitingDestination() throws {
        try start("waitingJob")
        defer { app.terminate() }
        let expected = "Pick a color for the empty state"
        let row = button(expected)
        let detail = app.staticTexts[expected].firstMatch
        XCTAssertFalse(app.buttons["Back"].firstMatch.exists)
        try tap(row, "waitingJob")
        let back = app.buttons["Back"].firstMatch
        _ = back.waitForExistence(timeout: 5)
        _ = try record("jobActivity", [detail, back])
        XCTAssertTrue(back.exists && visible(detail), "Expected activity for \(expected) after row tap")
        try tap(back, "closeActivity")
        XCTAssertTrue(row.waitForExistence(timeout: 4) && !back.exists)
    }

    func testLargeTasks() throws {
        try start(large: true)
        defer { app.terminate() }
        try tap(app.buttons["Tasks"].firstMatch, "largeTasks")
        try tap(button("Review board row 143"), "largeWaiting")
        try activity()
    }

    func testLargeDrafts() throws {
        try start("reviewRejected", large: true)
        defer { app.terminate() }
        let subject = "Route changes for Saturday"
        try tap(button(subject), "largeDraft")
        let close = app.buttons["Close"].firstMatch
        _ = close.waitForExistence(timeout: 4)
        // The list behind the sheet also contains the subject.
        let titles = app.staticTexts.matching(NSPredicate(format: "label == %@", subject)).allElementsBoundByIndex
        _ = try record("draftDetail", titles + [close])
        XCTAssertTrue(visible(close) && titles.filter { visible($0) }.count == 1, "Wrong or hidden draft")
        let toggle = app.switches["The class was wrong"].firstMatch
        for _ in 0..<4 where !visible(toggle) { app.drag(fromY: 0.74, toY: 0.45) }
        XCTAssertEqual(toggle.value as? String, "0")
        try tap(toggle, "changeClass")
        XCTAssertEqual(toggle.value as? String, "1")
        try tap(toggle, "restoreClass")
        XCTAssertEqual(toggle.value as? String, "0")
    }

    private func read(_ shot: XCUIScreenshot, region: CGRect) throws -> String {
        let image = shot.image
        let pixels = region.applying(.init(scaleX: image.scale, y: image.scale)).integral
        let crop = try XCTUnwrap(image.cgImage?.cropping(to: pixels))
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: crop, options: [:]).perform([request])
        let words = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        report("DESK pixels \(region) \(words)", in: self)
        return words
    }

    private func request(_ question: String, id: Int?, rejected: Int? = nil, byRow: Bool = false) throws {
        try start()
        defer { app.terminate() }
        try type(question)
        let before = try debugState(app)
        let jobs = try XCTUnwrap(before["inventory"] as? [String])
        XCTAssertEqual(jobs.count, 3)
        try tap(send, "request")
        let offline = app.staticTexts["Choose a Mac first."].firstMatch
        var refusedOffline = false
        if byRow {
            _ = try record("immediate", [offline, field])
            refusedOffline = offline.exists
        }
        let action = app.buttons["Stop and archive"].firstMatch
        let cancel = app.buttons["Cancel"].firstMatch
        let refusal = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "could not verify task")).firstMatch
        let header = app.staticTexts["Close this task?"].firstMatch
        let destructive = app.buttons.matching(NSPredicate(format: "label IN %@", ["Stop and archive","Archive task","Decline task"]))
        _ = (rejected == nil ? header : refusal).waitForExistence(timeout: 4)
        let shot = try record("response", [header, action, cancel, refusal, field])
        var problem: String?
        if destructive.count > 0 {
            let target = id == 143 ? "sample-site" : "sample-app"
            let title = id == 143 ? "Repair broken links in the release notes" : task
            let identity = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ AND label ENDSWITH %@",
                target, "#\(id ?? -1)")).firstMatch
            let description = app.staticTexts.matching(NSPredicate(format: "label == %@", title))
                .allElementsBoundByIndex.last ?? app.staticTexts[title].firstMatch
            if id == nil || !identity.exists || !description.exists || destructive.count != 1 {
                problem = "Wrong or ambiguous target for \(question)"
            } else if ![header, identity, description, action, cancel].allSatisfy({ visible($0) })
                        || !action.isEnabled || cancel.frame.maxY > send.frame.minY {
                problem = "Hidden identity, consequence or Cancel for \(question)"
            } else {
                // The title also occurs in the task row. XCTest can resolve a live
                // element back to that row. Read all matching rectangles from the
                // same hierarchy dump. A format change must leave this unverified.
                let top = identity.frame
                let bottom = action.frame
                let matches = app.debugDescription.components(separatedBy: "\n").compactMap { line -> CGRect? in
                    guard line.contains("StaticText,"), line.contains("label: '\(title)'"),
                          let start = line.range(of: "{{"), let end = line.range(of: "}}"),
                          start.upperBound < end.lowerBound else { return nil }
                    let values = line[start.upperBound..<end.lowerBound]
                        .split(whereSeparator: { ",{} ".contains($0) }).compactMap { Double($0) }
                    guard values.count == 4 else { return nil }
                    let r = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
                    return r.midY > top.midY && r.midY < bottom.midY ? r : nil
                }
                report("CONFIRM identity=\(top) title=\(matches) action=\(bottom)", in: self)
                if matches.count != 1 || matches[0].isEmpty || !app.frame.contains(matches[0])
                    || header.frame.maxY > top.minY || top.maxY > matches[0].minY
                    || matches[0].maxY > bottom.minY || bottom.maxY > cancel.frame.minY {
                    problem = matches.isEmpty ? "UNVERIFIED confirmation title frame for \(question)"
                        : "Overlapping or ambiguous confirmation for \(question)"
                }
                let area = CGRect(x: 0, y: header.frame.minY - 4, width: app.frame.width,
                                  height: cancel.frame.maxY - header.frame.minY + 8)
                let words = try read(shot, region: area)
                for part in [target, "#\(id ?? -1)", title, "Stop and archive", "Cancel"] where !words.contains(part) {
                    problem = "UNVERIFIED pixels for \(part). Inspect response"
                }
            }
            try tap(cancel, "cancel")
            _ = try record("cancelled", [action, cancel, field])
            XCTAssertFalse(cancel.exists || header.exists || destructive.count > 0)
        } else if let rejected {
            XCTAssertTrue(visible(refusal) && refusal.label.contains("#\(rejected). Open Tasks"), "Missing specific refusal")
        } else if byRow {
            let question = app.staticTexts.matching(NSPredicate(format:
                "label CONTAINS '143' AND label CONTAINS '872' AND label CONTAINS '?' AND label CONTAINS[c] 'row'")).firstMatch
            if !visible(question) {
                let reason = refusedOffline ? "Generic offline refusal" : "No row-specific clarification or confirmation"
                problem = "\(reason). Restored draft: \(field.value as? String ?? "unknown")"
            } else {
                _ = try record("clarification", [question])
            }
        } else {
            problem = "Missing confirmation for \(question)"
        }
        let after = try debugState(app)
        XCTAssertEqual(after["conversation"] as? String, before["conversation"] as? String)
        XCTAssertEqual(after["closes"] as? Int, 0, "Unexpected sample close after \(question)")
        XCTAssertEqual(after["inventory"] as? [String], jobs)
        XCTAssertTrue(visible(field))
        if let problem { XCTFail(problem) }
    }

    func testWorker() throws { try request("Close worker 143", id: 143) }
    func testReviewWorker() throws { try request("Stop worker 872", id: 872) }
    func testRow() throws { try request("Stop the worker on row 143", id: 872, byRow: true) }
    func testMissing() throws { try request("Close worker 999", id: nil, rejected: 999) }
    func testStale() throws { try request("Close worker 315", id: nil, rejected: 315) }
}
#endif
