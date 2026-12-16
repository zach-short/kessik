import XCTest
@testable import Kessik

/// What a tap on a job opens (item 104): the activity sheet, with the terminal link only for a
/// running or waiting job that has a session.
@MainActor
final class JobActivitySheetTests: XCTestCase {
    private func job(_ status: String) -> Assistant.Job {
        Assistant.Job(id: 7, session: "job-7", repo: "demo-app", path: "/work/demo-app", tier: "2",
                      model: "sonnet", task: "Fix the sort order", status: status, lastEvent: nil,
                      updatedAt: "2026-12-10T10:00:00Z", archivedAt: nil)
    }

    private func card(_ status: String) -> Assistant.Card {
        Assistant.Card(id: 7, repo: "demo-app", path: "/work/demo-app", tier: "2",
                       task: "Fix the sort order", warnings: [], status: status, lastEvent: nil)
    }

    func testTheTerminalLinkShowsForARunningOrWaitingJobWithASession() {
        for status in ["started", "waiting"] {
            let target = JobActivityTarget(job: job(status))
            XCTAssertTrue(target.activity.hasSession, status)
            XCTAssertEqual(target.terminal?.tmuxName, "job-7", status)
        }
    }

    func testNoTerminalLinkForAFinishedFailedOrNotStartedJob() {
        for status in ["finished", "failed", "approved", "rejected", "proposed"] {
            let target = JobActivityTarget(job: job(status))
            XCTAssertFalse(target.activity.hasSession, status)
            XCTAssertNil(target.terminal, status)
        }
    }

    func testNoTerminalLinkWhenTheJobHasNoSessionName() {
        var running = job("started")
        running.session = ""
        XCTAssertNil(JobActivityTarget(job: running).terminal)
    }

    func testAJobCardTargetNamesTheSessionOnlyWhileTheJobRuns() {
        XCTAssertEqual(JobActivityTarget(card: card("started")).terminal?.tmuxName, "job-7")
        XCTAssertEqual(JobActivityTarget(card: card("waiting")).terminal?.tmuxName, "job-7")
        XCTAssertNil(JobActivityTarget(card: card("finished")).terminal)
        XCTAssertNil(JobActivityTarget(card: card("failed")).terminal)
    }

    func testATapIsATargetValueNotALaunch() {
        // A tap builds the sheet's target. It carries the job and its activity; a terminal
        // launch exists only as a value the sheet's link reads.
        let target = JobActivityTarget(job: job("started"))
        XCTAssertEqual(target.id, 7)
        XCTAssertEqual(target.title, "demo-app")
        XCTAssertEqual(target.activity.look.stage, .working)
    }

    func testAProposedOrDeclinedCardOpensNoSheet() {
        XCTAssertFalse(JobActivityTarget.opensSheet(forCardStatus: "proposed"))
        XCTAssertFalse(JobActivityTarget.opensSheet(forCardStatus: "rejected"))
        for status in ["approved", "started", "waiting", "finished", "failed"] {
            XCTAssertTrue(JobActivityTarget.opensSheet(forCardStatus: status), status)
        }
    }
}


@MainActor
final class TaskQuestionTests: XCTestCase {
    private let reply = """
    ⏺ Which view should open?
    1. The project
       summary
    2. The list
    3. Another view
    ✻ Cooked for 31s
    ───────────────────────────
    """
    private let setup = """
    Teach auto mode about your environment?
    ❯ Also scan shell history   on
    Also scan your other repos  off
    Continue
    space to toggle · esc to cancel
    """

    func testSetupAndQuestionStaySeparate() throws {
        let pane = reply + "\n" + setup
        let question = try XCTUnwrap(TaskQuestion.read(pane))
        XCTAssertEqual(question.title, "Which view should open?")
        XCTAssertEqual(question.options, ["The project summary", "The list", "Another view"])
        XCTAssertTrue(question.setup)
        XCTAssertEqual(JobReply.classify(pane).state, .unknown)
        XCTAssertNil(JobAsk(screen: pane))
        XCTAssertFalse(ClaudeSetup.visible([ClaudeSetup.title]))
        XCTAssertFalse(ClaudeSetup.visible((setup + "\nNew reply\n❯ ").components(separatedBy: "\n")))
        XCTAssertTrue(TaskQuestion.read(setup)?.setup == true)
    }

    func testNumberedTextCannotSendKeysOrOverrideMenu() {
        XCTAssertEqual(TaskQuestion.read(reply)?.options.count, 3)
        XCTAssertNil(TaskQuestion.read("⏺ All done.\n1. Item\n2. Other"))
        XCTAssertNil(TaskQuestion.read("❯ Which one?\n1. First\n2. Second"))
        let menu = "Allow this edit?\n❯ 1. Yes\n  2. No\nEsc to cancel"
        XCTAssertTrue(TaskQuestion.read(menu)?.permission == true)
        XCTAssertNil(TaskQuestion.read("What next?\n1. Only one"))
    }

    func testReaderPreservesFailureAndReply() {
        let rows = [ReaderBlock(id: "a", kind: .tool, text: "a"), ReaderBlock(id: "b", kind: .tool, text: "b"),
                    ReaderBlock(id: "c", kind: .tool, text: "c", failed: true),
                    ReaderBlock(id: "d", kind: .reply, text: "Question?")]
        let groups = ReaderGroup.make(rows)
        XCTAssertEqual(groups.map(\.id), ["a", "c", "d"])
        XCTAssertEqual(groups.flatMap(\.blocks), rows)
    }
}

@MainActor
final class TaskDiscussionTests: XCTestCase {
    private func discussion() -> TaskDiscussion {
        let card = Assistant.Card(id: 7, repo: "demo", path: "/work/demo", tier: "2",
                                  task: "Check sorting", warnings: [], status: "started", lastEvent: nil)
        return TaskDiscussion(account: AssistantListAccount(nil, "agent"), target: JobActivityTarget(card: card))
    }

    func testDraftDoesNotFollowAnotherTaskOrLogin() {
        let chat = discussion()
        chat.draft = "Private question"
        var target = JobActivityTarget(card: .init(id: 7, repo: "demo", path: "/work/demo", tier: "2",
                                                   task: "Check sorting", warnings: [], status: "waiting", lastEvent: "needs"))
        XCTAssertTrue(chat.matches(target, account: chat.account))
        XCTAssertFalse(chat.matches(target, account: AssistantListAccount(nil, "different")))
        target.id = 8
        XCTAssertFalse(chat.matches(target, account: chat.account))
        target.id = chat.job
        target.task = "Unrelated"
        XCTAssertFalse(chat.matches(target, account: chat.account))
        target.task = chat.task
        target.title = "other"
        XCTAssertFalse(chat.matches(target, account: chat.account))
    }

    func testDoubleTapCannotQueueASecondQuestion() async throws {
        let chat = discussion()
        let first = try XCTUnwrap(TaskDiscussion.Question("Progress?"))
        let second = try XCTUnwrap(TaskDiscussion.Question("And now?"))
        await chat.run(nil, isCurrent: { true }) { _ in .init(job: 7, repo: "demo", turns: []) }
        await chat.run(first, isCurrent: { true }) { _ in
            await chat.run(second, isCurrent: { true }) { _ in
                XCTFail("A second request started")
                throw CancellationError()
            }
            let turn = TaskDiscussion.Turn(requestId: first.id, question: first.text, answer: "Started.")
            return .init(job: 7, repo: "demo", turns: [turn])
        }
        XCTAssertEqual(chat.turns?.map(\.id), [first.id])
    }

    func testOnlyAsksAboutTheSelectedTask() throws {
        let chat = discussion()
        let question = try XCTUnwrap(TaskDiscussion.Question("  Did it finish?\n"))
        let history = chat.payload(nil)
        XCTAssertEqual(Set(history.keys), ["job", "repo"])
        XCTAssertEqual(history["job"] as? Int, 7)
        XCTAssertEqual(history["repo"] as? String, "demo")
        let request = chat.payload(question)
        XCTAssertEqual(Set(request.keys), ["job", "repo", "question", "request_id"])
        XCTAssertEqual(request["question"] as? String, "Did it finish?")
        XCTAssertEqual(request["request_id"] as? String, question.id.uuidString)
        let line = try AssistantRequest.line("task-ask", payload: request)
        XCTAssertTrue(line.hasPrefix("task-ask "))
        XCTAssertEqual(line.split(separator: " ").count, 2)
        XCTAssertFalse(line.contains("finish"))
        XCTAssertNil(TaskDiscussion.Question(" \n"))
        let limit = String(repeating: "a\u{0301}", count: 500)
        XCTAssertNotNil(TaskDiscussion.Question(limit))
        XCTAssertNil(TaskDiscussion.Question(limit + "a"))
    }

    func testDecodesOldAndNewStatusSnapshots() throws {
        let json = """
            {"ok":true,"repo":"demo","job":7,"turns":[
            {"request_id":"780caf15-fcda-420a-891e-e1d337d96e32","question":"Done?","answer":"Working.",
             "observed_at":"2026-12-15T13:59:47+00:00","historical":true},
            {"request_id":"28b02b8d-c969-4992-a2b2-a912184727d7","question":"Now?","answer":"Stopped."}]}
            """
        let answer = try AssistantLink.decode(TaskDiscussion.Reply.self, from: json.replacingOccurrences(of: "\n", with: ""))
        XCTAssertEqual(answer.turns.map(\.answer), ["Working.", "Stopped."])
        XCTAssertEqual(answer.turns.first?.historical, true)
        XCTAssertNotNil(answer.turns.first?.observedAt.flatMap(Assistant.date))
    }

    func testLostAnswerCanRecoverByReadingOrRetryingTheSameRequest() async throws {
        for retry in [false, true] {
            let chat = discussion()
            let question = try XCTUnwrap(TaskDiscussion.Question("What changed?"))
            await chat.run(nil, isCurrent: { true }) { _ in .init(job: 7, repo: "demo", turns: []) }
            await chat.run(question, isCurrent: { true }) { _ in throw CancellationError() }
            XCTAssertEqual(chat.pending, question)
            XCTAssertNotNil(chat.error)
            await chat.run(retry ? chat.pending : nil, isCurrent: { true }) { body in
                XCTAssertEqual(body["request_id"] as? String, retry ? question.id.uuidString : nil)
                let turn = TaskDiscussion.Turn(requestId: question.id, question: question.text, answer: "Started.")
                return .init(job: 7, repo: "demo", turns: [turn])
            }
            XCTAssertNil(chat.pending)
            XCTAssertNil(chat.error)
            XCTAssertEqual(chat.turns?.count, 1)
        }
    }

    func testNoCrossTaskOrLateAccountResponses() async throws {
        let chat = discussion()
        var active = true
        let question = try XCTUnwrap(TaskDiscussion.Question("Any progress?"))
        let turn = TaskDiscussion.Turn(requestId: question.id, question: question.text, answer: "Private result")
        for bad in [TaskDiscussion.Reply(job: 8, repo: "demo", turns: [turn]),
                    .init(job: 7, repo: "other", turns: [turn]),
                    .init(job: 7, repo: "demo", turns: [turn, turn])] {
            await chat.run(nil, isCurrent: { true }) { _ in bad }
            XCTAssertNotNil(chat.error)
            XCTAssertNil(chat.turns)
        }
        await chat.run(nil, isCurrent: { active }) { _ in
            active = false
            return .init(job: 7, repo: "demo", turns: [turn])
        }
        XCTAssertNil(chat.turns)
        await chat.run(nil, isCurrent: { active }) { _ in
            XCTFail("Account changed")
            throw CancellationError()
        }
    }

    func testRejectsMissingOrWrongQuestionReceipt() async throws {
        let chat = discussion()
        let question = try XCTUnwrap(TaskDiscussion.Question("Any progress?"))
        await chat.run(nil, isCurrent: { true }) { _ in .init(job: 7, repo: "demo", turns: []) }
        for bad in [TaskDiscussion.Turn(requestId: question.id, question: "Other text", answer: "Bad"),
                    .init(requestId: UUID(), question: question.text, answer: "Bad")] {
            await chat.run(question, isCurrent: { true }) { _ in
                .init(job: 7, repo: "demo", turns: [bad])
            }
            XCTAssertNotNil(chat.error)
            XCTAssertEqual(chat.turns?.count, 0)
            XCTAssertEqual(chat.pending, question)
        }
    }

    func testOldServerDoesNotFallbackToSendingWork() async {
        let chat = discussion()
        var calls = 0
        await chat.run(nil, isCurrent: { true }) { _ in
            calls += 1
            throw AssistantLink.Refused(message: "ValueError: unknown verb 'task-ask'")
        }
        XCTAssertEqual(calls, 1)
        XCTAssertNil(chat.turns)
        XCTAssertTrue(chat.error?.contains("Update") == true)
    }
}

/// Item 162: who acts next, read the way the owner reads at 2 a.m. The reader, its cue words, the
/// screen model and the cases were frozen before the brief existed. Expected answers live only here.
/// The baseline screen transcribes the sheet's order at c7dfb66 (no brief); the new screen puts the
/// brief above that same content. This is a model of a skim, not a human trial.
@MainActor
final class TaskBriefDecisionTests: XCTestCase {
    enum Who: String { case owner, worker, nobody }

    static let cues: [(String, Who)] = [
        ("Nothing needs you", .nobody), ("Needs you", .owner), ("Needs input", .owner), ("Your turn", .owner),
        ("Ready for review", .owner), ("Could not", .owner), ("Blocked", .owner), ("failed", .owner),
        ("Failed", .owner), ("Working", .worker), ("Starting", .worker), ("Running", .worker),
        ("Verified", .nobody), ("Done", .nobody), ("passed", .nobody),
    ]

    struct Size { let name: String; let cpr: Int; let rows: Int }
    /// iPhone 17: 370 points of text width and about 718 points of scroll height below the top bar.
    /// Body text at the default size fits about 40 characters a row and 35 rows; at AX5 (53 points)
    /// about 13 characters and 11 rows.
    static let sizes = [Size(name: "default", cpr: 40, rows: 35), Size(name: "AX5", cpr: 13, rows: 11)]

    static func cue(_ line: String) -> Who? {
        var best: (String.Index, Who)?
        for (word, who) in cues {
            if let r = line.range(of: word), best == nil || r.lowerBound < best!.0 { best = (r.lowerBound, who) }
        }
        if let best { return best.1 }
        return line.hasSuffix("?") ? .owner : nil
    }

    struct Score { let who: Who?; let words: Int; let endRow: Int; let identity: Bool; let seconds: Double }

    /// Reads top to bottom and decides at the first cue. 200 words a minute, 2 seconds a scroll.
    static func read(_ lines: [String], size: Size, task: String) -> Score {
        var words = 0, row = 0
        var identity = false
        let key = task.split(separator: " ").prefix(3).joined(separator: " ")
        for line in lines {
            words += line.split(separator: " ").count
            row += max(1, Int((Double(line.count) / Double(size.cpr)).rounded(.up)))
            if row <= size.rows, line.contains(key) { identity = true }
            if let who = cue(line) {
                return Score(who: who, words: words, endRow: row, identity: identity,
                             seconds: Double(words) / (200.0 / 60.0) + 2.0 * Double((row - 1) / size.rows))
            }
        }
        return Score(who: nil, words: words, endRow: row, identity: identity,
                     seconds: Double(words) / (200.0 / 60.0) + 2.0 * Double(row / size.rows))
    }

    struct Case {
        let name: String; let status: String; let event: String?; let verified: Bool; let reviewed: Bool
        let question: String?; let options: [String]; let permissionAsk: String?
        let reports: [String]; let task: String; let minutes: Double; let expect: Who
    }

    static func ago(_ c: Case) -> String { AgentActivity.ago(now.addingTimeInterval(-c.minutes * 60), now: now) }

    static func baseline(_ c: Case) -> [String] {
        var l = ["Ask about this task"]
        let q = c.question != nil
        if q { l.append(c.question!); l += c.options.enumerated().map { "\($0.offset + 1) \($0.element)" } }
        if c.verified { l.append("Verified one new line in README.md") }
        else if !c.reports.isEmpty && !q { l.append("Worker updates"); l += c.reports }
        if !c.task.isEmpty && !c.verified { l.append(c.task) }
        let word: String = {
            if c.verified && c.reviewed { return "Test passed" }
            if c.status == "finished" && !c.reviewed { return "Ready for review" }
            if c.permissionAsk != nil { return "Needs you" }
            switch c.status {
            case "started": return "Working"
            case "waiting": return c.event == "stop" ? "Your turn" : "Needs you"
            case "finished": return "Done"
            case "failed": return "Could not start"
            default: return "Starting"
            }
        }()
        l.append("\(word), \(ago(c)) in demo-app")
        if let ask = c.permissionAsk { l.append(ask) }
        return l
    }

    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func input(_ c: Case) -> TaskBrief.Input {
        TaskBrief.Input(status: c.status, lastEvent: c.event, verified: c.verified, reviewed: c.reviewed,
                        question: c.question.map { TaskQuestion(title: $0, options: c.options) },
                        ask: c.permissionAsk, report: c.reports.last, task: c.task,
                        progressAt: now.addingTimeInterval(-c.minutes * 60), checkedAt: now)
    }

    static func brief(_ c: Case) -> [String] { TaskBrief(input(c), now: now).lines + baseline(c) }

    static let title = "Fix the sort order in the task list"
    static let frozen = [
        Case(name: "A waiting question", status: "waiting", event: "stop", verified: false, reviewed: false,
             question: "41 tests pass. Should I also update the changelog?", options: ["Yes, update it", "No, leave it"],
             permissionAsk: nil, reports: [], task: title, minutes: 2, expect: .owner),
        Case(name: "B stale progress", status: "started", event: "started", verified: false, reviewed: false,
             question: nil, options: [], permissionAsk: nil,
             reports: ["Progress: 41 of 41 unit tests passed", "Progress: running the UI tests next"],
             task: "Add search to the archive page", minutes: 180, expect: .owner),
        Case(name: "C failed check", status: "waiting", event: "stop", verified: false, reviewed: false,
             question: nil, options: [], permissionAsk: nil,
             reports: ["Result: 40 of 41 tests passed; testSortOrder failed on iPhone 17."],
             task: title, minutes: 5, expect: .owner),
        Case(name: "D verified result", status: "finished", event: "stop", verified: true, reviewed: true,
             question: nil, options: [], permissionAsk: nil, reports: ["Result: 41 of 41 tests passed."],
             task: title, minutes: 4, expect: .nobody),
    ]
    /// Written with the frozen set, before the brief, and not used while tuning.
    static let unseen = [
        Case(name: "E permission prompt", status: "waiting", event: "needs", verified: false, reviewed: false,
             question: nil, options: [], permissionAsk: "Bash command\nswift test --filter Sort\nDo you want to proceed?",
             reports: ["Progress: 12 of 41 tests passed so far"], task: "Speed up the sort tests", minutes: 1, expect: .owner),
        Case(name: "F finished unverified", status: "finished", event: "stop", verified: false, reviewed: false,
             question: nil, options: [], permissionAsk: nil, reports: ["Result: all 41 tests passed."],
             task: "Rename the archive button", minutes: 20, expect: .owner),
        Case(name: "G live progress", status: "started", event: "started", verified: false, reviewed: false,
             question: nil, options: [], permissionAsk: nil, reports: ["Progress: 30 of 41 tests passed, running the rest"],
             task: "Tidy the settings page", minutes: 1, expect: .worker),
        Case(name: "H failed job", status: "failed", event: "end", verified: false, reviewed: false,
             question: nil, options: [], permissionAsk: nil, reports: ["Result: 41 tests passed before the build failed."],
             task: "Ship the widget", minutes: 40, expect: .owner),
        Case(name: "I blocked turn", status: "waiting", event: "stop", verified: false, reviewed: false,
             question: nil, options: [], permissionAsk: nil, reports: ["Result: 41 tests passed. Blocked: the signing key is missing."],
             task: "Archive the release build", minutes: 8, expect: .owner),
    ]

    struct Tally: Equatable { var wrong = 0; var words = 0; var seconds = 0.0; var firstScreen = 0 }

    static func tally(_ label: String, _ cases: [Case], size: Size, _ screen: (Case) -> [String]) -> Tally {
        var t = Tally()
        for c in cases {
            let s = read(screen(c), size: size, task: c.task)
            let right = s.who == c.expect
            if !right { t.wrong += 1 }
            if right, s.endRow <= size.rows, s.identity { t.firstScreen += 1 }
            t.words += s.words
            t.seconds += s.seconds
            print("ITEM162 \(label) \(size.name) \(c.name): \(s.who?.rawValue ?? "none") (expect \(c.expect.rawValue)), "
                  + "\(s.words) words, row \(s.endRow), task named \(s.identity), \(String(format: "%.1f", s.seconds)) s")
        }
        print("ITEM162 \(label) \(size.name): wrong \(t.wrong)/\(cases.count), words \(t.words), "
              + "\(String(format: "%.1f", t.seconds)) s, first-screen right call naming the task \(t.firstScreen)/\(cases.count)")
        return t
    }

    func testBaselineMisreadsStaleProgressAndAFailedCheck() {
        for size in Self.sizes {
            let t = Self.tally("baseline", Self.frozen, size: size, Self.baseline)
            XCTAssertEqual(t.wrong, 2, size.name)
            XCTAssertEqual(t.firstScreen, 0, size.name)
        }
    }

    func testTheBriefNamesTheNextPersonOnTheFirstScreen() {
        for size in Self.sizes {
            let t = Self.tally("brief", Self.frozen, size: size, Self.brief)
            XCTAssertEqual(t.wrong, 0, size.name)
            XCTAssertEqual(t.firstScreen, Self.frozen.count, size.name)
            XCTAssertLessThanOrEqual(t.seconds / Double(Self.frozen.count), 10, size.name)
        }
    }

    func testHeldOutCases() {
        for size in Self.sizes {
            let base = Self.tally("baseline-unseen", Self.unseen, size: size, Self.baseline)
            let t = Self.tally("brief-unseen", Self.unseen, size: size, Self.brief)
            XCTAssertEqual(t.wrong, 0, size.name)
            XCTAssertLessThanOrEqual(t.wrong, base.wrong, size.name)
        }
    }

    /// Two plausible mistakes must score worse than the brief: stale progress drawn as live, and a
    /// failed check summarised as a pass.
    func testPlausibleFailuresScoreWorse() {
        let size = Self.sizes[1]
        let good = Self.tally("brief", Self.frozen, size: size, Self.brief)
        let staleAsLive = Self.tally("stale-as-live", Self.frozen, size: size) { c in
            var input = Self.input(c)
            input.progressAt = Self.now
            return TaskBrief(input, now: Self.now).lines + Self.baseline(c)
        }
        let failAsPass = Self.tally("fail-as-pass", Self.frozen, size: size) { c in
            var lines = Self.brief(c)
            if c.reports.last.map(TaskBrief.reportsFailure) == true { lines[0] = "Done. Tests passed." }
            return lines
        }
        XCTAssertGreaterThan(staleAsLive.wrong, good.wrong)
        XCTAssertGreaterThan(failAsPass.wrong, good.wrong)
    }

    /// Two workers in one project: the brief of each names its own task, and a waiting worker and a
    /// running one never share a headline, symbol or tone.
    func testTwoWorkersInOneProjectStayApart() {
        let waiting = TaskBrief(Self.input(Self.frozen[0]), now: Self.now)
        var liveCase = Self.input(Self.frozen[1])
        liveCase.progressAt = Self.now.addingTimeInterval(-60)
        let running = TaskBrief(liveCase, now: Self.now)
        XCTAssertEqual(waiting.next, .owner)
        XCTAssertEqual(running.next, .worker)
        XCTAssertNotEqual(waiting.headline, running.headline)
        XCTAssertNotEqual(waiting.symbol, running.symbol)
        XCTAssertNotEqual(waiting.tone, running.tone)
        XCTAssertNotEqual(waiting.task, running.task)
    }

    func testNoReportBecomesAVerdictAndOnlyTheCheckVerifies() {
        for c in Self.frozen + Self.unseen where !c.verified {
            let brief = TaskBrief(Self.input(c), now: Self.now)
            XCTAssertFalse(brief.headline.contains("Verified"), c.name)
            XCTAssertFalse(brief.headline.contains("passed"), c.name)
            if let report = c.reports.last, brief.change?.contains(report) == true {
                XCTAssertTrue(brief.change?.contains("Worker") == true, c.name)
            }
        }
        XCTAssertNil(TaskBrief(Self.input(Self.frozen[3]), now: Self.now).unverified)
    }

    func testAStoppedReadIsNotShownAsLive() {
        var input = Self.input(Self.unseen[2])
        input.checkedAt = Self.now.addingTimeInterval(-10 * 60)
        input.readStopped = true
        let brief = TaskBrief(input, now: Self.now)
        XCTAssertEqual(brief.next, .unknown)
        XCTAssertTrue(brief.change?.hasPrefix("Last checked 10 min ago.") == true)
        input.checkedAt = nil
        input.readStopped = false
        input.progressAt = nil
        XCTAssertEqual(TaskBrief(input, now: Self.now).headline, "Checking the worker")
    }

    static func running(_ now: Date = TaskBriefDecisionTests.now) -> TaskBrief {
        TaskBrief(.init(status: "started", lastEvent: "started", task: "Tidy the settings page",
                        progressAt: now.addingTimeInterval(-60), checkedAt: now), now: now)
    }

    /// Audit B1: the waiting stage itself (status `waiting`, event `needs` or none), with and
    /// without a plain question, never reads like a running worker.
    func testAWaitingWorkerNeverLooksLikeARunningOne() {
        let running = Self.running()
        XCTAssertEqual(running.next, .worker)
        let question = TaskQuestion(title: "Which branch should I use?", options: ["main", "release"])
        for event in ["needs", nil] as [String?] {
            for asked in [question, nil] as [TaskQuestion?] {
                let label = "\(event ?? "nil") \(asked == nil ? "no question" : "question")"
                let input = TaskBrief.Input(status: "waiting", lastEvent: event, question: asked,
                                            report: "Progress: 41 tests passed", task: "Speed up the sort tests",
                                            progressAt: Self.now, checkedAt: Self.now)
                let brief = TaskBrief(input, now: Self.now)
                XCTAssertEqual(brief.next, .owner, label)
                XCTAssertTrue(brief.headline.hasPrefix("Needs you"), label)
                XCTAssertNotEqual(brief.headline, running.headline, label)
                XCTAssertNotEqual(brief.symbol, running.symbol, label)
                XCTAssertNotEqual(brief.tone, running.tone, label)
                if asked != nil { XCTAssertEqual(brief.change, question.title, label) }
            }
        }
    }

    /// Audit B2: a sheet opened from a chat card knows no change time. It never says Working on
    /// that alone, and a job stuck while the owner watches becomes Needs you.
    func testAChatCardJobWithNoChangeTimeIsNotDrawnAsLive() {
        func brief(watched minutes: Double, stopped: Bool = false) -> TaskBrief {
            TaskBrief(.init(status: "started", lastEvent: nil, report: "Progress: running the UI tests",
                            task: "Add search to the archive page", progressAt: nil, checkedAt: Self.now,
                            watchingSince: Self.now.addingTimeInterval(-minutes * 60), readStopped: stopped), now: Self.now)
        }
        let early = brief(watched: 2)
        XCTAssertEqual(early.next, .unknown)
        XCTAssertFalse(early.headline.contains("Working"))
        XCTAssertNil(TaskBriefDecisionTests.cue(early.headline))
        let stuck = brief(watched: 31, stopped: true)
        XCTAssertEqual(stuck.next, .owner)
        XCTAssertTrue(stuck.headline.hasPrefix("Needs you: no change seen"))
        // With the job's real change time from the jobs list, an hours-old job is stale at once.
        let known = TaskBrief(.init(status: "started", lastEvent: nil, task: "Add search to the archive page",
                                    progressAt: Self.now.addingTimeInterval(-3 * 3600), checkedAt: Self.now,
                                    watchingSince: Self.now), now: Self.now)
        XCTAssertEqual(known.next, .owner)
        XCTAssertEqual(known.headline, "Needs you: no progress for 3 h")
    }

    /// Audit N3: the stale rule's boundary, and stale progress wins over a stopped read.
    func testStaleBoundaryAt29And30Minutes() {
        func brief(_ minutes: Double, checked: Double = 0, stopped: Bool = false) -> TaskBrief {
            TaskBrief(.init(status: "started", lastEvent: "started", task: "Tidy the settings page",
                            progressAt: Self.now.addingTimeInterval(-minutes * 60),
                            checkedAt: Self.now.addingTimeInterval(-checked * 60), readStopped: stopped), now: Self.now)
        }
        XCTAssertEqual(brief(29).next, .worker)
        XCTAssertEqual(brief(29).headline, "Working. Nothing needs you yet.")
        XCTAssertEqual(brief(30).next, .owner)
        XCTAssertEqual(brief(30).headline, "Needs you: no progress for 30 min")
        XCTAssertEqual(brief(180, checked: 10, stopped: true).next, .owner)
        // Progress just before the last read, with the read stopped since: unknown, not stale.
        XCTAssertEqual(brief(11, checked: 10, stopped: true).next, .unknown)
    }

    func testPrintedOutputIgnoresTheSpinner() {
        let a = "⏺ Running the tests\n  ⎿  12 passed\n✻ Cooking… (35s)\n❯ "
        let b = "⏺ Running the tests\n  ⎿  12 passed\n✻ Cooking… (36s)\n❯ "
        let c = "⏺ Running the tests\n  ⎿  13 passed\n✻ Cooking… (37s)\n❯ "
        XCTAssertEqual(JobFollow.printed(a), JobFollow.printed(b))
        XCTAssertNotEqual(JobFollow.printed(b), JobFollow.printed(c))
    }
}
