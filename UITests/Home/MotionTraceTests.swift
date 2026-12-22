#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class MotionTraceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        app?.terminate()
        app = nil
    }

    private struct Frame {
        var values: [String: Any]
        var events: [[String: Any]] { values["events"] as? [[String: Any]] ?? [] }
        var t: Int { values["t"] as? Int ?? 0 }
        var phase: String { values["phase"] as? String ?? "" }
    }

    private func readTrace() throws -> [Frame] {
        let element = app.otherElements["debug.trace"]
        XCTAssertTrue(element.waitForExistence(timeout: 20), "No debug.trace element")
        let value = try XCTUnwrap(element.value as? String)
        let info = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any])
        let path = try XCTUnwrap(info["path"] as? String)
        XCTAssertTrue(path.contains("/tmp/ui-trace/"), "The trace is not in the app's tmp folder: \(path)")
        let text = try String(contentsOfFile: path, encoding: .utf8)
        let kept = XCTAttachment(string: text)
        kept.name = "trace-\(info["case"] ?? "")"
        kept.lifetime = .keepAlways
        add(kept)
        return try text.split(separator: "\n").map {
            Frame(values: try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]))
        }
    }

    func testScrollingLongChatLeavesOneLinePerFrame() throws {
        app = XCUIApplication.kessik(["-KessikFixture", "longChat"])
        app.launchEnvironment["KESSIK_UI_CASE"] = "motion-longchat"
        app.launch()
        _ = try debugState(app)
        Thread.sleep(forTimeInterval: 2)
        app.scrollPageUp()
        app.scrollPageUp()
        Thread.sleep(forTimeInterval: 1)
        app.scrollPageDown()
        app.scrollPageDown()
        app.scrollPageDown()
        app.scrollPageDown()
        Thread.sleep(forTimeInterval: 1.5)
        app.drag(fromY: 0.75, toY: 0.35)
        Thread.sleep(forTimeInterval: 2)

        let frames = try readTrace()
        XCTAssertGreaterThan(frames.count, 100, "About one line per display frame over 8 s")
        for key in ["t", "offset", "y", "content", "container", "top", "bottom", "user", "phase",
                    "minimized", "drop", "keyboard", "selection", "scrollToCount"] {
            XCTAssertTrue(frames.allSatisfy { $0.values[key] != nil }, "A frame has no \(key)")
        }
        let times = frames.map(\.t)
        XCTAssertEqual(times, times.sorted())
        let gaps = zip(times.dropFirst(), times).map { $0 - $1 }
        let sorted = gaps.sorted()
        report("TRACE frames \(frames.count) median gap \(sorted[sorted.count / 2]) ms max gap \(sorted.last ?? 0) ms",
               in: self)
        XCTAssertLessThan(sorted[sorted.count / 2], 40, "The median frame gap")
        XCTAssertEqual(frames.first?.values["selection"] as? String, "chat")

        let scrollTos = frames.flatMap(\.events).filter { $0["e"] as? String == "scrollTo" }
        XCTAssertFalse(scrollTos.isEmpty, "No scrollTo event")
        XCTAssertTrue(scrollTos.allSatisfy { ($0["caller"] as? String)?.isEmpty == false }, "A scrollTo without its caller")
        XCTAssertEqual(frames.last?.values["scrollToCount"] as? Int, scrollTos.count,
                       "The state's count and the trace's events agree")
        report("TRACE scrollTo callers \(scrollTos.compactMap { $0["caller"] as? String })", in: self)
        let moved = frames.filter { $0.phase == "interacting" }
        XCTAssertFalse(moved.isEmpty, "No frame while a finger scrolled")
        for frame in frames where frame.phase == "interacting" || frame.phase == "decelerating" {
            XCTAssertTrue(frame.events.allSatisfy { $0["e"] as? String != "scrollTo" },
                          "A scrollTo while the person scrolled: \(frame.values)")
        }
    }

    func testPullPastTheEndOfLongTasks() throws {
        app = XCUIApplication.kessik(["-KessikFixture", "longTasks"])
        app.launchEnvironment["KESSIK_UI_CASE"] = "motion-longtasks-pull"
        app.launch()
        _ = try debugState(app)
        Thread.sleep(forTimeInterval: 2)
        for _ in 0..<14 { app.scrollPageDown() }
        Thread.sleep(forTimeInterval: 1.5)
        app.drag(fromY: 0.75, toY: 0.35)
        Thread.sleep(forTimeInterval: 2)
        let frames = try readTrace()
        let past = frames.filter { frame in
            let v = frame.values
            guard let y = v["y"] as? Double, let top = v["top"] as? Double, let bottom = v["bottom"] as? Double,
                  let content = v["content"] as? Double, let container = v["container"] as? Double else { return false }
            return y + top > max(0, content + top + bottom - container) + 1
        }
        report("TRACE tasks frames \(frames.count), past the end \(past.count)", in: self)
        XCTAssertFalse(past.isEmpty, "No frame past the end of the page")
    }
}
#endif
