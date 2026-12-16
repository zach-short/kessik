import XCTest
@testable import Kessik

/// Item 128: held-out routing cases, written after the method and the frozen cases were fixed.
/// They reuse the frozen simulator in `TaskLineTests`. After the owner chose tap-to-answer only
/// (2026-12-16), each expectation is the one for a pill set only by Answer; the steps are as first
/// written, plus `.notice` steps. Fix round 2 (review T1) gave H02, H04, H06 and H07 back the tap
/// on Answer they need to reach `AnswerRoute.decide`, and their refusals.
@MainActor
final class AnswerRouteHeldOutTests: XCTestCase {
    typealias T = TaskLineTests
    static let c = T.job(51, "Rename the settings screen", at: "2026-12-16T11:00:00Z", repo: "home-server")
    static let d = T.job(52, "Rename the settings screen", at: "2026-12-16T11:01:00Z", repo: "kessik")
    static let both: [T.Step] = [.notice(51), .notice(52), .data([c, d], plain: [51, 52])]

    static let heldOut: [T.Case] = [
        T.Case(name: "H01 same title in two repos, owner picks the older", steps: both + [.choose(51)],
               text: "Call it Preferences", fresh: [c, d], expect: .task(51)),
        T.Case(name: "H02 same title, pill job archived at the press", steps: both + [.choose(52)],
               text: "Call it Preferences", fresh: [c, T.with(d, archived: "2026-12-16T11:02:00Z")], expect: .refused),
        T.Case(name: "H03 pick, then x, then type: goes to chat", steps: both + [.choose(51), .clearX],
               text: "What time is it", fresh: [c, d], expect: .chat),
        T.Case(name: "H04 pill job vanishes from the list", steps: [.notice(51), .data([c], plain: [51]), .choose(51)],
               text: "Call it Preferences", fresh: [d], expect: .refused),
        T.Case(name: "H05 relaunch, both still wait, no pick: newest", steps: both + [.relaunch, .data([c, d], plain: [51, 52])],
               text: "Call it Preferences", fresh: [c, d], expect: .chat),
        T.Case(name: "H06 a reply that ends with a backslash is refused", steps: [.notice(51), .data([c], plain: [51]), .choose(51)],
               text: "Call it Preferences\\", fresh: [c], expect: .refused),
        T.Case(name: "H07 needs event after typing began", steps: [.notice(51), .data([c], plain: [51]), .choose(51), .type("Call"),
                                                                    .data([T.with(c, event: "needs")], plain: [51])],
               text: "Call it Preferences", fresh: [T.with(c, event: "needs")], expect: .refused),
    ]

    func testHeldOutCases() {
        let sim = T()
        let result = sim.score(Self.heldOut)
        print("ITEM128 held-out: \(Self.heldOut.count) cases, wrong \(result.wrong.count)")
        XCTAssertEqual(result.wrong, [])
    }
}
