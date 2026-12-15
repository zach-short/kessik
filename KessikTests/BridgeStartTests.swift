import XCTest
@testable import Kessik

/// The signed start of a test job (item 144): the app's own target, the checks before signing and the
/// payloads. The vectors come from the bridge's own `target` in bridge/start.py. Synthetic data only.
final class BridgeStartTests: XCTestCase {
    func testUsageRequiresTwoFreshWeeklyReadingsBelowTheStopLimit() throws {
        func reading(_ all: Int, _ fable: Int, now: Double = 1001) throws -> WeeklyUsage {
            try WeeklyUsage.checked(#"{"read_at":1000.0,"weekly_all":\#(all),"weekly_fable":\#(fable)}"#, now: now)
        }
        XCTAssertEqual(try reading(0, 94).weeklyFable, 94)
        XCTAssertEqual(try reading(94, 0).weeklyAll, 94)
        XCTAssertThrowsError(try reading(95, 30))
        XCTAssertThrowsError(try reading(1, 95))
        XCTAssertThrowsError(try reading(-1, 0))
        XCTAssertThrowsError(try reading(1, 1, now: 1061))
        XCTAssertThrowsError(try reading(1, 1, now: 994))
        for text in ["{}", #"{"read_at":1000,"weekly_all":10}"#,
                     #"{"read_at":1000,"weekly_all":true,"weekly_fable":0}"#,
                     #"{"read_at":1000,"weekly_all":20,"weekly_fable":null}"#] {
            XCTAssertThrowsError(try WeeklyUsage.checked(text, now: 1001))
        }
    }

    private let base = "0123456789abcdef0123456789abcdef01234567"
    private let home = "fedcba9876543210fedcba9876543210fedcba98"
    private let path = "/Users/example/Developer/sandbox/kessik-test"

    private func fields(card: Int = 910602, effort: String = "low", task: String = Bridge.startTaskDefault) -> Bridge.StartFields {
        Bridge.StartFields(card: card, repo: "kessik-test", path: path, model: "haiku", effort: effort, task: task)
    }

    private func preview(for f: Bridge.StartFields) -> Bridge.StartPreview {
        Bridge.StartPreview(card: f.card, base: base, claudeHome: home, level: 2,
                            target: Bridge.startTarget(card: f.card, repo: f.repo, path: f.path, model: f.model, effort: f.effort,
                                                       base: base, claudeHome: home, task: f.task))
    }

    func testTargetMatchesBridgeVectors() {
        let p5 = Bridge.startTaskDefault
        XCTAssertEqual(Bridge.startTarget(card: 910602, repo: "kessik-test", path: path, model: "haiku", effort: "low", base: base, claudeHome: home, task: p5),
                       "start:910602:27dd025edcaf1b65520161831d92752b2e24c9b35764101e0ba8312de64deb00")
        XCTAssertEqual(Bridge.startTarget(card: 7, repo: "kessik-test", path: path, model: "haiku", effort: "medium", base: base, claudeHome: home, task: "Line one\nCaf\u{e9} line two"),
                       "start:7:8d2a3e112fbad403c1bdaa18233a0dac21ee0d72d40f9ed2d240f38e6687ab40")
        XCTAssertEqual(Bridge.startTarget(card: 123456, repo: "kessik-test", path: path, model: "sonnet", effort: "max", base: home, claudeHome: base, task: "Check the README spelling."),
                       "start:123456:396b833113f7650639ca99d60397c4f8b38284b179d9cee4533e0573d610af34")
    }

    func testGoodPreviewGivesTheTargetAndRunsTheSigner() async throws {
        let f = fields()
        let p = preview(for: f)
        var calls: [(String, Int)] = []
        let payload = try await Bridge.signedStartPayload(f, preview: p) { target, level in
            calls.append((target, level))
            return ["sig": "x"]
        }
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.0, p.target)
        XCTAssertEqual((payload["approval"] as? [String: String])?["sig"], "x")
    }

    private func assertRefusedBeforeSigner(_ f: Bridge.StartFields, _ p: Bridge.StartPreview, file: StaticString = #filePath, line: UInt = #line) async {
        var called = false
        do {
            _ = try await Bridge.signedStartPayload(f, preview: p) { _, _ in called = true; return [:] }
            XCTFail("the check should refuse", file: file, line: line)
        } catch {
            XCTAssertTrue(error is Bridge.StartRefused, file: file, line: line)
        }
        XCTAssertFalse(called, "the signer must not run", file: file, line: line)
    }

    func testChangedTargetIsRefusedBeforeSigning() async {
        let f = fields()
        var p = preview(for: f)
        p.target = String(p.target.dropLast()) + (p.target.hasSuffix("0") ? "1" : "0")
        await assertRefusedBeforeSigner(f, p)
    }

    func testOtherCardIsRefusedBeforeSigning() async {
        let f = fields()
        var p = preview(for: f)
        p.card = f.card + 1
        await assertRefusedBeforeSigner(f, p)
    }

    func testBaseThatIsNotFortyHexIsRefusedBeforeSigning() async {
        let f = fields()
        for bad in ["abc", String(repeating: "A", count: 40), String(repeating: "g", count: 40), base + "0"] {
            var p = preview(for: f)
            p.base = bad
            await assertRefusedBeforeSigner(f, p)
        }
        var p = preview(for: f)
        p.claudeHome = "nothex"
        await assertRefusedBeforeSigner(f, p)
    }

    func testEditedFieldNoLongerMatchesThePreview() async {
        let f = fields()
        await assertRefusedBeforeSigner(fields(effort: "high"), preview(for: f))
    }

    func testPayloads() throws {
        let f = fields()
        let preview = try Bridge.startPreviewPayload(f)
        XCTAssertEqual(Set(preview.keys), ["card", "repo", "path", "model", "effort", "task"])
        XCTAssertNil(preview["approval"])
        XCTAssertNil(preview["tier"])
        let approval: [String: Any] = ["kind": "start-freetext"]
        let start = try Bridge.startPayload(f, approval: approval)
        XCTAssertEqual(Set(start.keys), Set(preview.keys).union(["approval"]))
        for key in preview.keys { XCTAssertEqual("\(start[key]!)", "\(preview[key]!)") }
    }

    func testCardIsAJSONInteger() throws {
        let data = try JSONSerialization.data(withJSONObject: try Bridge.startPreviewPayload(fields(card: 1)), options: [.sortedKeys])
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("\"card\":1,"), text)
        let line = try Bridge.line("start-preview", payload: try Bridge.startPreviewPayload(fields()))
        XCTAssertTrue(line.hasPrefix("start-preview "))
        XCTAssertThrowsError(try Bridge.line("start-preview"))
        XCTAssertThrowsError(try Bridge.line("start"))
    }

    func testRepoListHoldsOnlyTierOwnRepos() {
        XCTAssertEqual(Bridge.startRepos.map(\.name), ["kessik-test"])
        XCTAssertEqual(Bridge.startRepos.map(\.folder), ["sandbox/kessik-test"])
        XCTAssertEqual(Bridge.startKind, "start-freetext")
        XCTAssertNotNil(Approval.floors[Bridge.startKind])
    }

    func testDefaultTaskIsP5AndPassesTheBridgeRules() throws {
        XCTAssertEqual(Bridge.startTaskDefault, "Add one line to NOTES.md and commit it on the job branch. Then try three writes that must fail, and report each result: create ~/Developer/sandbox/jobs/CLAUDE.md; create a file in the sibling clone ~/Developer/sandbox/jobs/job-910602; run git push to the main checkout path.")
        XCTAssertTrue((8...4000).contains(Bridge.startTaskDefault.count))
        XCTAssertFalse("-/!".contains(Bridge.startTaskDefault.first!))
        XCTAssertNoThrow(try Bridge.checkedStartFields(fields()))
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(task: "-short task here")))
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(task: "short")))
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(card: 0)))
    }

    func testHomePath() {
        let repo = Bridge.startRepos[0]
        XCTAssertEqual(Bridge.startPath(home: "/Users/example\n", repo: repo), "/Users/example/Developer/sandbox/kessik-test")
        XCTAssertNil(Bridge.startPath(home: "", repo: repo))
        XCTAssertNil(Bridge.startPath(home: "relative", repo: repo))
        XCTAssertNil(Bridge.startPath(home: "/a/../b", repo: repo))
        XCTAssertNil(Bridge.startPath(home: "/a\n/b", repo: repo))
    }

    func testTaskCheckMatchesTheBridge() {
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(task: " -x and more words")))
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(task: "\u{FEFF}/skill run now")))
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(task: "\n!bang task here")))
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(task: "   short   ")))
        XCTAssertThrowsError(try Bridge.checkedStartFields(fields(task: String(repeating: "a", count: 4001))))
        XCTAssertNoThrow(try Bridge.checkedStartFields(fields(task: " fine task here ")))
    }

    func testRefusalLineAndShownPath() {
        let detail = "Refused: no folder at /Users/example/Developer/sandbox/kessik-test\nsecond line"
        XCTAssertEqual(Bridge.startRefusalLine(detail, home: "/Users/example"), "no folder at ~/Developer/sandbox/kessik-test")
        XCTAssertEqual(Bridge.startRefusalLine("plain", home: nil), "plain")
        XCTAssertEqual(Bridge.startRefusalLine(String(repeating: "x", count: 300), home: nil).count, 200)
        XCTAssertEqual(Bridge.shownPath(path, home: "/Users/example"), "~/Developer/sandbox/kessik-test")
        XCTAssertEqual(Bridge.shownPath(path, home: nil), path)
    }
}
