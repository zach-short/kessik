import XCTest

@MainActor
final class StateTests: XCTestCase {
    static let states: [UIState] = [
        UIState("sampleMinimized", shows: "Sessions"),
        UIState("sampleSessions", shows: "site-build", moves: "the symbol of a Working session turns"),
        UIState("agentChat", shows: "water the plants"),
        UIState("chipsChat", shows: "Not now, thank you"),
    ]

    func testNamesMatchTheApp() throws { try checkNames(Self.states) }

    func testEachStateTwice() throws { try checkStates(Self.states) }
}
