import XCTest
@testable import Kessik

/// The rule that moves the chat box beside the minimized tab bar and back.
final class TabBarMinimizerTests: XCTestCase {
    func testAScrollDownPastTheTopZoneMinimizes() {
        var bar = TabBarMinimizer()
        bar.scrolled(to: 20)
        bar.scrolled(to: 30)
        XCTAssertFalse(bar.minimized, "inside the top zone nothing changes")
        bar.scrolled(to: 50)
        XCTAssertTrue(bar.minimized)
    }

    func testASmallScrollDoesNothing() {
        var bar = TabBarMinimizer()
        bar.scrolled(to: 100, byUser: false)
        bar.scrolled(to: 104)
        XCTAssertFalse(bar.minimized)
    }

    func testAScrollUpExpands() {
        var bar = TabBarMinimizer()
        bar.scrolled(to: 200)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 400)
        bar.scrolled(to: 396)
        XCTAssertTrue(bar.minimized, "less than the travel keeps it minimized")
        bar.scrolled(to: 390)
        XCTAssertFalse(bar.minimized)
    }

    func testAMoveRightAfterAChangeDoesNotUndoIt() {
        var bar = TabBarMinimizer()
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
        var bar = TabBarMinimizer()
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
        var bar = TabBarMinimizer()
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
        var bar = TabBarMinimizer()
        bar.scrolled(to: 200)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 300)
        bar.scrolled(to: 296)
        bar.scrolled(to: 299)
        XCTAssertTrue(bar.minimized)
        bar.scrolled(to: 292)
        XCTAssertFalse(bar.minimized, "the up run started at 299")
    }
}
