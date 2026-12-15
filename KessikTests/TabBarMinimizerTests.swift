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
}
