import Observation
import XCTest
@testable import Kessik

/// The rule that moves the chat box beside the minimized tab bar and back.
final class TabBarMinimizerTests: XCTestCase {
    func testContinuousScrollDoesNotInvalidateTheBar() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 100)
        XCTAssertTrue(bar.minimized)
        withObservationTracking {
            _ = bar.minimized
        } onChange: {
            XCTFail("The shell should only update when the bar changes state")
        }
        for offset in 101...1000 {
            bar.scrolled(to: CGFloat(offset))
        }
        bar.scrolled(to: 200, byUser: false)
        XCTAssertTrue(bar.minimized)
    }

    func testAScrollDownPastTheTopZoneMinimizes() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 20)
        bar.scrolled(to: 30)
        XCTAssertFalse(bar.minimized, "inside the top zone nothing changes")
        bar.scrolled(to: 50)
        XCTAssertTrue(bar.minimized)
    }

    func testASmallScrollDoesNothing() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 100, byUser: false)
        bar.scrolled(to: 104)
        XCTAssertFalse(bar.minimized)
    }

    func testAScrollUpExpands() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 200)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 400)
        bar.scrolled(to: 396)
        XCTAssertTrue(bar.minimized, "less than the travel keeps it minimized")
        bar.scrolled(to: 390)
        XCTAssertFalse(bar.minimized)
    }

    func testAMoveRightAfterAChangeDoesNotUndoIt() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 200)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 180)
        XCTAssertTrue(bar.minimized, "inside the settle distance of the change")
        bar.scrolled(to: 170)
        XCTAssertFalse(bar.minimized, "past the settle distance a scroll up expands")
        bar.scrolled(to: 185)
        XCTAssertFalse(bar.minimized, "an inset bounce back down does not minimize at once")
    }

    func testAScrollThatCodeMadeChangesNothing() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 900, byUser: false)
        XCTAssertFalse(bar.minimized)
        bar.scrolled(to: 905)
        XCTAssertFalse(bar.minimized, "the anchor moved with the code scroll")
        bar.scrolled(to: 920)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 100, byUser: false)
        XCTAssertTrue(bar.minimized, "a code scroll never expands")
    }

    func testTheTopAndExpandBringItBack() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 200)
        bar.scrolled(to: 0)
        XCTAssertFalse(bar.minimized)
        bar.scrolled(to: 300)
        XCTAssertTrue(bar.minimized)
        bar.expand()
        XCTAssertFalse(bar.minimized)
        bar.scrolled(to: 303)
        XCTAssertFalse(bar.minimized, "after expand a new run starts at the last offset")
        bar.scrolled(to: 310)
        XCTAssertTrue(bar.minimized)
    }

    func testAChangeOfDirectionStartsANewRun() {
        let bar = TabBarMinimizer()
        bar.scrolled(to: 200)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 300)
        bar.scrolled(to: 296)
        bar.scrolled(to: 299)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 292)
        XCTAssertFalse(bar.minimized, "the up run started at 299")
    }

    func testTheBounceAtTheBottomDoesNotExpand() {
        // 1000 points of content in a 600 point page with 100 points of bottom inset: the end is 500.
        func at(_ y: CGFloat) -> CGFloat {
            TabBarMinimizer.offset(y: y, content: 1000, container: 600, top: 0, bottom: 100)
        }
        let bar = TabBarMinimizer()
        bar.scrolled(to: at(200))
        bar.scrolled(to: at(500))
        XCTAssertTrue(bar.minimized)
        for y: CGFloat in [530, 560, 540, 510, 500] { bar.scrolled(to: at(y)) }
        XCTAssertTrue(bar.minimized, "the pull past the end and its bounce back are no move")
        bar.scrolled(to: at(480))
        XCTAssertFalse(bar.minimized, "a real scroll up still expands")
    }

    func testAShortPageHasItsEndAtTheTop() {
        XCTAssertEqual(TabBarMinimizer.offset(y: 30, content: 200, container: 600, top: 0, bottom: 50), 0)
        XCTAssertEqual(TabBarMinimizer.offset(y: -20, content: 200, container: 600, top: 0, bottom: 50), -20)
    }

    // MARK: Replay of a recorded trace (row 149)

    /// Frames of a real pull past the end of the Tasks page and its bounce back, from the motion trace
    /// of `UITests/Home/MotionTraceTests.testPullPastTheEndOfLongTasks` (fixture longTasks, iPhone 17
    /// simulator, 2026-12-16, frames 1971 to 2061 of 2237 of `motion-longtasks-pull.jsonl`; the keys
    /// are the trace's own). The page rests at the end (offset 2903), the finger drags 150 pt past
    /// it, and the bounce returns it to the end.
    private static let pullPastTheEnd: [String] = [
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2793,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2797.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2801.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2806,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2806,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2815,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2819.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2824.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2829,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2833.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2833.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2842.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2847.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2851.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2856.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2861,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2865,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2869.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2869.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2878,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2882.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2886.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2890.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2894.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2898.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2898.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2905.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2909.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2913,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2916.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2919.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2922.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2925.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2928.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2931,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2933.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2935.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2937.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"interacting"}"#,
        #"{"y":2939,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2920.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2904.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2889.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2877,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2865.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2855.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2846.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2839,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2832.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2826.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2821.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2817,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2813,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2809.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2806.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2804.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2802,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2800.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2798.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2797.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2796,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2795,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2794.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2793.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2792.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2792.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2791.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2791.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2791,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2790.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2790.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2790.3,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2790,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2790,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2789.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2789.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2789.7,"content":3629,"container":874,"top":114,"bottom":34,"phase":"decelerating"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
        #"{"y":2789,"content":3629,"container":874,"top":114,"bottom":34,"phase":"idle"}"#,
    ]

    /// The `y`, `content`, `container`, `top` and `bottom` of each line.
    private static func frames(_ lines: [String]) throws -> [(y: CGFloat, content: CGFloat, container: CGFloat, top: CGFloat, bottom: CGFloat, phase: String)] {
        try lines.map { line in
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            func number(_ key: String) throws -> CGFloat { CGFloat(try XCTUnwrap(json[key] as? Double)) }
            return (try number("y"), try number("content"), try number("container"), try number("top"),
                    try number("bottom"), json["phase"] as? String ?? "")
        }
    }

    func testReplayOfARecordedPullPastTheEndChangesNothing() throws {
        let frames = try Self.frames(Self.pullPastTheEnd)
        let end = frames[0].content + frames[0].top + frames[0].bottom - frames[0].container
        XCTAssertGreaterThan(frames.map(\.y).max()! + frames[0].top, end + 100, "the recording pulls well past the end")
        XCTAssertTrue(frames.contains { $0.phase == "interacting" } && frames.contains { $0.phase == "decelerating" })
        let bar = TabBarMinimizer()
        bar.scrolled(to: 100)
        bar.scrolled(to: end)
        XCTAssertTrue(bar.minimized)
        for (number, frame) in frames.enumerated() {
            // As a page that lets the finger change the bar reports it, whatever the shell says today.
            let offset = TabBarMinimizer.offset(y: frame.y, content: frame.content, container: frame.container,
                                                top: frame.top, bottom: frame.bottom)
            bar.scrolled(to: offset, byUser: true)
            XCTAssertTrue(bar.minimized, "frame \(number): the pull or its bounce changed the bar")
        }
    }

    /// The same frames without the hold at the end, as before the fix of 2026-12-11: the bounce back
    /// reads as a scroll up, so the bar expands. Proves the recording can tell a wrong rule.
    func testTheSameReplayWithoutTheHoldExpandsTheBar() throws {
        let bar = TabBarMinimizer()
        let frames = try Self.frames(Self.pullPastTheEnd)
        bar.scrolled(to: 100)
        bar.scrolled(to: frames[0].y + frames[0].top)
        XCTAssertTrue(bar.minimized)
        for frame in frames { bar.scrolled(to: frame.y + frame.top, byUser: true) }
        XCTAssertFalse(bar.minimized)
    }
}
