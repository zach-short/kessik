import XCTest

extension XCUIApplication {
    func drag(fromY: CGFloat, toY: CGFloat) {
        let start = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fromY))
        let end = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: toY))
        start.press(forDuration: 0.01, thenDragTo: end)
    }

    func scrollPageDown() { drag(fromY: 0.7, toY: 0.3) }
    func scrollPageUp() { drag(fromY: 0.3, toY: 0.7) }
}
