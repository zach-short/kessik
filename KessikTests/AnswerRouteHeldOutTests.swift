import XCTest
@testable import Kessik

/// Item 128: held-out routing cases, written after the method and the frozen cases were fixed.
/// They reuse the frozen simulator in `TaskLineTests`.
@MainActor
final class AnswerRouteHeldOutTests: XCTestCase {
    typealias T = TaskLineTests
    static let c = T.job(51, "Rename the settings screen", at: "2026-12-16T11:00:00Z", repo: "home-server")
    static let d = T.job(52, "Rename the settings screen", at: "2026-12-16T11:01:00Z", repo: "kessik")

    static let heldOut: [T.Case] = [
        T.Case(name: "H01 same title in two repos, owner picks the older", steps: [.data([c, d], plain: [51, 52]), .choose(51)],
               text: "Call it Preferences", fresh: [c, d], expect: .task(51)),
        T.Case(name: "H02 same title, pill job archived at the press", steps: [.data([c, d], plain: [51, 52])],
               text: "Call it Preferences", fresh: [c, T.with(d, archived: "2026-12-16T11:02:00Z")], expect: .refused),
        T.Case(name: "H03 pick, then x, then type: goes to chat", steps: [.data([c, d], plain: [51, 52]), .choose(51), .clearX],
               text: "What time is it", fresh: [c, d], expect: .chat),
        T.Case(name: "H04 pill job vanishes from the list", steps: [.data([c], plain: [51])],
               text: "Call it Preferences", fresh: [d], expect: .refused),
        T.Case(name: "H05 relaunch, both still wait, no pick: newest", steps: [.data([c, d], plain: [51, 52]), .relaunch,
                                                                            .data([c, d], plain: [51, 52])],
               text: "Call it Preferences", fresh: [c, d], expect: .task(52)),
        T.Case(name: "H06 a reply that ends with a backslash is refused", steps: [.data([c], plain: [51])],
               text: "Call it Preferences\\", fresh: [c], expect: .refused),
        T.Case(name: "H07 needs event after typing began", steps: [.data([c], plain: [51]), .type("Call"),
                                                                    .data([T.with(c, event: "needs")], plain: [51])],
               text: "Call it Preferences", fresh: [T.with(c, event: "needs")], expect: .refused),
    ]

    func testHeldOutCases() {
        let sim = T()
        var wrong: [String] = []
        for c in Self.heldOut {
            let (dest, _) = sim.run(c)
            if dest != c.expect { wrong.append("\(c.name): got \(dest), want \(c.expect)") }
        }
        print("ITEM128 held-out: \(Self.heldOut.count) cases, wrong \(wrong.count)")
        XCTAssertEqual(wrong, [])
    }
}
