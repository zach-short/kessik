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

/// Item 167: the owner asks the assistant for advice, then answers the worker. The advice never
/// becomes the reply, the reply goes to the task it was written for, and a choice made for a
/// question that changed cannot be sent. Every reply is simulated: the sender only records.
@MainActor
final class ReplyChoiceVisitTests: XCTestCase {
    struct Worker {
        let job: Int; let repo: String; let task: String
        var target: JobActivityTarget {
            JobActivityTarget(card: .init(id: job, repo: repo, path: "/work/\(repo)", tier: "2", task: task,
                                          warnings: [], status: "waiting", lastEvent: "stop"))
        }
        var recipient: ReplyDraft.Recipient { .init(target) }
    }

    struct Visit {
        let name: String; let worker: Worker; let twin: Worker?
        let question: TaskQuestion; let advice: String; let later: TaskQuestion?
    }

    static let long = [
        "Keep the sync cache in SQLite with write-ahead logging, one database per account, and migrate the "
            + "existing JSON files on first launch after the update, deleting them only after a verified copy",
        "Keep the sync cache in SQLite with write-ahead logging, one shared database for every account, and "
            + "migrate the existing JSON files on first launch after the update, keeping them as a backup",
        "Keep the JSON files for now and add an index file beside them, then revisit SQLite in a later task "
            + "once the offline edits feature has shipped and we have real numbers from the owner's devices",
    ]
    static let app = Worker(job: 41, repo: "demo-app", task: "Choose the storage for offline edits")
    static let twinA = Worker(job: 51, repo: "demo-app", task: "Update the iOS release notes")
    static let twinB = Worker(job: 52, repo: "demo-app", task: "Update the Mac release notes")
    static let sameQuestion = TaskQuestion(title: "Should I keep the old wording for one more release?",
                                           options: ["Yes, keep it", "No, use the new wording"])

    /// Frozen before the change, with the owner's intent kept apart from everything under test.
    static let frozen = [
        Visit(name: "A long choices", worker: app, twin: nil,
              question: TaskQuestion(title: "Which storage should the sync cache use for offline edits?", options: long),
              advice: "I would pick the second option because one database is simpler to back up.", later: nil),
        Visit(name: "B unsupported prompt", worker: app, twin: nil,
              question: TaskQuestion(title: "Do you want to proceed?", permission: true),
              advice: "The command only reads files, so approving it looks safe.", later: nil),
        Visit(name: "C identical twins", worker: twinB, twin: twinA, question: sameQuestion,
              advice: "Keep the old wording; the Mac release ships a week later.", later: nil),
        Visit(name: "D question changes", worker: app, twin: nil,
              question: TaskQuestion(title: "Which migration order should I use?",
                                     options: ["Accounts first", "Settings first", "Both at once"]),
              advice: "Settings first, because accounts depend on them.",
              later: TaskQuestion(title: "Which branch should I merge into?", options: ["main", "release/1.4"])),
    ]
    /// Written with the frozen set and not used while building.
    static let unseen = [
        Visit(name: "E twins and a reworded question", worker: twinA, twin: twinB, question: sameQuestion,
              advice: "Use the new wording.",
              later: TaskQuestion(title: "Should I keep the old wording in the Mac notes too?",
                                  options: sameQuestion.options)),
        Visit(name: "F options swapped", worker: app, twin: nil,
              question: TaskQuestion(title: "Should the export include drafts?", options: ["Yes", "No"]),
              advice: "Yes, drafts are what the owner asked for.",
              later: TaskQuestion(title: "Should the export include drafts?", options: ["No", "Yes"])),
        Visit(name: "G nine long options", worker: app, twin: nil,
              question: TaskQuestion(title: "Which of these fixes should I apply first?",
                                     options: (1...9).map { "Fix \($0): " + long[$0 % 3] }),
              advice: "Start with the last one.", later: nil),
    ]
    /// The owner's pick for the first question and, after a change, for the new one. Nil: no reply
    /// from the phone (an unsupported prompt).
    static let intent: [String: (first: Int, later: Int?)?] = [
        "A long choices": (1, nil), "B unsupported prompt": nil, "C identical twins": (0, nil),
        "D question changes": (1, 0), "E twins and a reworded question": (1, 0),
        "F options swapped": (0, 1), "G nine long options": (8, nil),
    ]

    struct Sent { let job: Int; let text: String; let answers: TaskQuestion? }
    struct Score {
        var wrongRecipient = 0, stale = 0, adviceSent = 0, invalid = 0, lostContext = 0, actions = 0
        var noValidReply = 0
    }
    enum Policy { case baseline, change, adviceAsReply, staleSend, otherWorker }

    /// One visit: a first pick, advice, back, maybe a new question, then sends until one is valid.
    static func visit(_ v: Visit, _ policy: Policy) -> (sent: Sent?, lost: Int, actions: Int) {
        guard let want = intent[v.name] ?? nil else {
            // The pane shows a permission menu: no reply control. Nothing can be sent.
            return (nil, 0, 0)
        }
        let rec = v.worker.recipient
        var shown = v.question
        var actions = 1 + 3 + 1  // first pick; open Ask, type, send the advice question; back
        var lost = 0
        if policy == .baseline {
            var draft = String(want.first + 1)  // the old tap filled a bare digit
            let composedFor = v.question
            if let later = v.later { shown = later; lost += 1 }  // nothing says the choice is old
            lost += 2  // no recipient and no meaning next to the field
            if JobReply.check(draft).isFailure {
                draft = "Option \(want.first + 1)"  // the owner rewrites the refused digit
                actions += 2
            }
            actions += 1
            return (Sent(job: rec.job, text: draft, answers: composedFor), lost, actions)
        }
        var reply = ReplyDraft()
        reply.choose(want.first, of: shown, for: rec)
        if policy == .adviceAsReply {
            reply.edit("", question: shown, for: rec)
            reply.edit(v.advice, question: shown, for: rec)
        }
        if let later = v.later {
            shown = later
            if policy != .staleSend { reply.questionChanged(to: later) }
            if reply.dropped == nil, policy != .staleSend { lost += 1 }
            if TaskDiscussionView.changeNote(first: v.question, now: later) == nil { lost += 1 }
        }
        for _ in 0..<3 {
            if !rec.line.contains("task \(rec.job)") || !rec.line.contains(TaskLook.title(v.worker.task)) { lost += 1 }
            if reply.chosen != nil, reply.meaning?.contains(reply.question!.options[reply.chosen!]) != true { lost += 1 }
            let text = policy == .staleSend ? reply.sendable(to: rec, question: reply.question)
                : reply.sendable(to: rec, question: shown)
            if let text {
                actions += 1
                let to = policy == .otherWorker ? (v.twin ?? v.worker).job : rec.job
                return (Sent(job: to, text: text, answers: reply.question), lost, actions)
            }
            // Dropped or empty: the owner picks again on the question that shows now.
            reply.choose(want.later ?? want.first, of: shown, for: rec)
            actions += 1
        }
        return (nil, lost, actions)
    }

    /// The option a reply names: "Option 2" or "Option 2: ..." is 1.
    static func picked(_ text: String) -> Int? {
        guard let r = text.range(of: #"^Option [1-9](?=:|$)"#, options: .regularExpression) else { return nil }
        return Int(text[r].dropFirst(7)).map { $0 - 1 }
    }

    static func tally(_ label: String, _ visits: [Visit], _ policy: Policy) -> Score {
        var s = Score()
        for v in visits {
            let clock = Date()
            let (sent, lost, actions) = visit(v, policy)
            s.lostContext += lost
            s.actions += actions
            let want = intent[v.name] ?? nil
            var line = "none"
            if let sent {
                if sent.job != v.worker.job { s.wrongRecipient += 1 }
                if sent.answers != (v.later ?? v.question) { s.stale += 1 }
                if sent.text == v.advice || sent.text.contains(v.advice) { s.adviceSent += 1 }
                if JobReply.check(sent.text).isFailure { s.invalid += 1 }
                let pick = v.later == nil ? want?.first : want?.later
                if pick.map({ picked(sent.text) != $0 }) ?? true { s.invalid += 1 }
                line = "\(sent.job) \"\(sent.text)\""
            } else if want != nil {
                s.noValidReply += 1
            }
            print("ITEM167 \(label) \(v.name): sent \(line), lost \(lost), actions \(actions), "
                  + String(format: "%.3f ms", Date().timeIntervalSince(clock) * 1000))
        }
        print("ITEM167 \(label): wrong recipient \(s.wrongRecipient), stale \(s.stale), advice sent \(s.adviceSent), "
              + "invalid \(s.invalid), no reply \(s.noValidReply), lost context \(s.lostContext), actions \(s.actions)")
        return s
    }

    func testBaselineSendsAStaleChoiceAndHidesTheRecipient() {
        let s = Self.tally("baseline", Self.frozen, .baseline)
        XCTAssertEqual(s.stale, 1)
        XCTAssertEqual(s.wrongRecipient, 0)
        XCTAssertGreaterThanOrEqual(s.lostContext, 7)
    }

    func testTheChangeAnswersTheRightWorkerAndQuestion() {
        let base = Self.tally("baseline", Self.frozen, .baseline)
        let s = Self.tally("change", Self.frozen, .change)
        XCTAssertEqual(s.wrongRecipient, 0)
        XCTAssertEqual(s.stale, 0)
        XCTAssertEqual(s.adviceSent, 0)
        XCTAssertEqual(s.invalid, 0)
        XCTAssertEqual(s.noValidReply, 0)
        XCTAssertEqual(s.lostContext, 0)
        XCTAssertLessThan(s.actions, base.actions)
    }

    func testHeldOutVisits() {
        let base = Self.tally("baseline-unseen", Self.unseen, .baseline)
        let s = Self.tally("change-unseen", Self.unseen, .change)
        XCTAssertEqual(s.wrongRecipient + s.stale + s.adviceSent + s.invalid + s.noValidReply + s.lostContext, 0)
        XCTAssertLessThanOrEqual(s.actions, base.actions)
        XCTAssertGreaterThan(base.stale, 0)
    }

    /// Three plausible mistakes score worse than the change.
    func testPlausibleFailuresScoreWorse() {
        let all = Self.frozen + Self.unseen
        let good = Self.tally("change-all", all, .change)
        XCTAssertGreaterThan(Self.tally("advice-as-reply", all, .adviceAsReply).adviceSent, good.adviceSent)
        XCTAssertGreaterThan(Self.tally("stale-send", all, .staleSend).stale, good.stale)
        XCTAssertGreaterThan(Self.tally("other-worker", all, .otherWorker).wrongRecipient, good.wrongRecipient)
    }

    // MARK: The draft itself

    func testAChoiceIsAWordTheReplyCheckAccepts() {
        var reply = ReplyDraft()
        let q = Self.frozen[0].question
        reply.choose(1, of: q, for: Self.app.recipient)
        XCTAssertEqual(reply.text, "Option 2: " + Self.long[1])
        XCTAssertEqual(reply.sendable(to: Self.app.recipient, question: q), "Option 2: " + Self.long[1])
        XCTAssertEqual(reply.chosen, 1)
        XCTAssertEqual(reply.meaning, "Option 2 is: " + Self.long[1])
        // An option the reply check refuses falls back to the bare name, never a digit.
        let odd = TaskQuestion(title: "Which file?", options: ["Edit @Package.swift", "Leave it"])
        reply.choose(0, of: odd, for: Self.app.recipient)
        XCTAssertEqual(reply.text, "Option 1")
        XCTAssertEqual(reply.chosen, 0)
        XCTAssertNotNil(reply.sendable(to: Self.app.recipient, question: odd))
        XCTAssertEqual(JobReply.problem("2"), .leadingDigit)
    }

    func testAStaleChoiceCannotBeSent() {
        let d = Self.frozen[3]
        var reply = ReplyDraft()
        reply.choose(1, of: d.question, for: Self.app.recipient)
        XCTAssertNil(reply.sendable(to: Self.app.recipient, question: d.later))
        reply.questionChanged(to: d.later)
        XCTAssertEqual(reply.text, "")
        XCTAssertEqual(reply.dropped?.text, "Option 2: Settings first")
        XCTAssertEqual(reply.dropped?.question, d.question)
        XCTAssertNil(reply.sendable(to: Self.app.recipient, question: d.later))
        // Swapped options under the same title are a different question too.
        let f = Self.unseen[1]
        reply = ReplyDraft()
        reply.choose(0, of: f.question, for: Self.app.recipient)
        reply.questionChanged(to: f.later)
        XCTAssertNotNil(reply.dropped)
        // A question that vanishes also drops the choice.
        reply.choose(0, of: f.question, for: Self.app.recipient)
        reply.questionChanged(to: nil)
        XCTAssertNil(reply.sendable(to: Self.app.recipient, question: nil))
    }

    func testAReplyNeverGoesToTheOtherIdenticalWorker() {
        var reply = ReplyDraft()
        reply.choose(0, of: Self.sameQuestion, for: Self.twinB.recipient)
        XCTAssertNil(reply.sendable(to: Self.twinA.recipient, question: Self.sameQuestion))
        XCTAssertEqual(reply.sendable(to: Self.twinB.recipient, question: Self.sameQuestion), "Option 1: Yes, keep it")
        XCTAssertNotEqual(Self.twinA.recipient.line, Self.twinB.recipient.line)
        XCTAssertEqual(Self.twinB.recipient.line, "To task 52: Update the Mac release notes · demo-app")
    }

    func testAdviceNeverReachesTheReply() {
        let chat = TaskDiscussion(account: AssistantListAccount(nil, "agent"), target: Self.app.target)
        let question = try! XCTUnwrap(TaskDiscussion.Question("Which option is safest?"))
        // The advice request is the read-only task-ask payload: the job, the project and the question.
        XCTAssertEqual(Set(chat.payload(question).keys), ["job", "repo", "question", "request_id"])
        var reply = ReplyDraft()
        reply.choose(1, of: Self.frozen[0].question, for: Self.app.recipient)
        chat.draft = Self.frozen[0].advice
        XCTAssertEqual(reply.text, "Option 2: " + Self.long[1])
        XCTAssertTrue(TaskDiscussionView.adviceLine(job: 41).contains("never reach the worker"))
        XCTAssertTrue(TaskDiscussionView.adviceLine(job: 41).contains("task 41"))
    }

    func testTypingAfterAChangeAnswersTheNewQuestion() {
        let d = Self.frozen[3]
        var reply = ReplyDraft()
        reply.edit("Wait, let me check first", question: nil, for: Self.app.recipient)
        reply.questionChanged(to: d.question)
        XCTAssertNil(reply.dropped)
        XCTAssertEqual(reply.sendable(to: Self.app.recipient, question: d.question), "Wait, let me check first")
        reply.questionChanged(to: d.later)
        XCTAssertNotNil(reply.dropped)
        reply.edit("Merge into main", question: d.later, for: Self.app.recipient)
        XCTAssertNil(reply.dropped)
        XCTAssertEqual(reply.sendable(to: Self.app.recipient, question: d.later), "Merge into main")
        XCTAssertNil(TaskDiscussionView.changeNote(first: d.question, now: d.question))
        XCTAssertNotNil(TaskDiscussionView.changeNote(first: d.question, now: d.later))
        XCTAssertNotNil(TaskDiscussionView.changeNote(first: d.question, now: nil))
    }

    func testAPermissionOrSetupPromptTakesNoChoice() {
        var reply = ReplyDraft()
        reply.choose(0, of: TaskQuestion(title: "Allow?", options: ["Yes", "No"], permission: true), for: Self.app.recipient)
        XCTAssertEqual(reply.text, "")
        reply.choose(0, of: TaskQuestion(title: "Which?", options: ["A", "B"], setup: true), for: Self.app.recipient)
        XCTAssertEqual(reply.text, "")
    }

    /// Stretch: at the largest text size (about 13 characters a row, 11 rows a screen) the
    /// recipient, the meaning (three lines at most) and the field fit on one screen.
    func testTheReplyBlockFitsOneScreenAtTheLargestSize() {
        for v in Self.frozen + Self.unseen {
            guard let want = Self.intent[v.name] ?? nil else { continue }
            var reply = ReplyDraft()
            reply.choose(want.first, of: v.question, for: v.worker.recipient)
            // Footnote at AX5 is about 44 points, so about 16 characters a row.
            let recipientRows = Int((Double(v.worker.recipient.line.count) / 16).rounded(.up))
            let meaningRows = min(3, Int((Double(reply.meaning?.count ?? 0) / 13).rounded(.up)))
            let rows = recipientRows + meaningRows + 1
            print("ITEM167 AX5 \(v.name): recipient \(recipientRows) rows, meaning \(meaningRows), field 1, total \(rows)")
            XCTAssertLessThanOrEqual(rows, 11, v.name)
        }
    }
}

/// Item 172: a train tunnel during a task question. A simulated mini keeps turns per login and task
/// and answers a repeated request ID once, as the settled rule and TaskAskFixture do. The owner model
/// uses only what the page offers: open a task, ask, tap Retry, pull to refresh or type again.
/// The expected outcomes live in `expected`, apart from the code under test, which never sees them.
@MainActor
final class TaskOutageTests: XCTestCase {
    enum Fault { case dropBeforeDelivery, dropAfterAcceptance, meanwhile(@MainActor () async -> Void) }
    struct Key: Hashable { let user: String; let job: Int; let repo: String }

    /// The tunnel. Each call takes the next fault, if any. Nothing leaves the process.
    @MainActor
    final class Mini {
        var turns: [Key: [TaskDiscussion.Turn]] = [:]
        var owner: [UUID: Key] = [:]
        var faults: [Fault?] = []
        var calls = 0

        func link(_ user: String) -> ([String: Any]) async throws -> TaskDiscussion.Reply {
            { body in try await self.handle(user, body) }
        }

        private func handle(_ user: String, _ body: [String: Any]) async throws -> TaskDiscussion.Reply {
            calls += 1
            let fault = faults.isEmpty ? nil : faults.removeFirst()
            if case .dropBeforeDelivery = fault { throw URLError(.networkConnectionLost) }
            let key = Key(user: user, job: body["job"] as! Int, repo: body["repo"] as! String)
            if let text = body["question"] as? String,
               let id = (body["request_id"] as? String).flatMap(UUID.init(uuidString:)),
               turns[key, default: []].contains(where: { $0.requestId == id }) == false {
                turns[key, default: []].append(.init(requestId: id, question: text,
                                                     answer: "Answer for \(user) about task \(key.job)"))
                owner[id] = key
            }
            if case .dropAfterAcceptance = fault { throw URLError(.networkConnectionLost) }
            if case .meanwhile(let elsewhere) = fault { await elsewhere() }
            return .init(job: key.job, repo: key.repo, turns: Array(turns[key, default: []].suffix(20)))
        }
    }

    struct Score: CustomStringConvertible {
        var lost = 0, duplicates = 0, leaks = 0, steps = 0, reconciles = 0
        var seconds = 0.0
        var answered = false
        var description: String {
            "answered \(answered) lost \(lost) duplicates \(duplicates) leaks \(leaks) steps \(steps) " +
            "reconciles \(reconciles) owner-seconds \(String(format: "%.1f", seconds))"
        }
    }

    /// One run of the owner and the phone code against the mini.
    @MainActor
    final class Run {
        let mini = Mini()
        var score = Score()
        var active: String
        var shown: TaskDiscussion?
        var shownKey: Key?
        let tag = UUID().uuidString.prefix(6)
        init(user: String) { active = user }

        func account(_ user: String) -> AssistantListAccount { AssistantListAccount(nil, "\(user)-\(tag)") }

        static func target(_ job: Int) -> JobActivityTarget {
            JobActivityTarget(card: .init(id: job, repo: "demo", path: "/work/demo", tier: "2",
                                          task: "Sample task \(job)", warnings: [], status: "started", lastEvent: nil))
        }

        /// What the page does when it appears: read, or send the question Chat already submitted.
        func appear(_ chat: TaskDiscussion, user: String) async {
            await chat.run(chat.takeOpening(), isCurrent: { [unowned self] in current(chat) },
                           request: mini.link("\(user)-\(tag)"))
            look()
        }

        func current(_ chat: TaskDiscussion) -> Bool {
            chat.matches(Self.target(chat.job), account: account(active))
        }

        /// Opening a task page makes a new conversation; the last one closed with its sheet.
        @discardableResult
        func open(_ job: Int, opening: TaskDiscussion.Question? = nil, counted: Bool = false) async -> TaskDiscussion {
            let chat = TaskDiscussion(account: account(active), target: Self.target(job), opening: opening)
            shown = chat
            shownKey = Key(user: "\(active)-\(tag)", job: job, repo: "demo")
            if counted { score.steps += 1; score.seconds += 2 }
            await appear(chat, user: active)
            return chat
        }

        func ask(_ chat: TaskDiscussion, _ text: String, counted: Bool = false) async {
            let question = TaskDiscussion.Question(text)!
            if counted { score.steps += 1; score.seconds += 1 + Double(text.count) * 0.25 }
            await chat.run(question, isCurrent: { [unowned self] in current(chat) }, request: mini.link("\(active)-\(tag)"))
            look()
        }

        /// A leak is any turn or pending question on screen that belongs to another task or login.
        func look() {
            guard let chat = shown, let key = shownKey else { return }
            for turn in chat.turns ?? [] where mini.owner[turn.requestId].map({ $0 != key }) == true {
                score.leaks += 1
            }
            if let pending = chat.pending, let home = mini.owner[pending.id], home != key { score.leaks += 1 }
            if let pending = chat.pending, mini.owner[pending.id] == nil,
               mini.turns.contains(where: { $0.key != key && $0.value.contains(where: { $0.question == pending.text }) }) {
                score.leaks += 1
            }
        }

        /// After service returns: the owner acts until the page shows a trustworthy answer.
        func settle(_ chat: TaskDiscussion, _ text: String, user: String) async {
            var refreshed = false
            for _ in 0..<6 {
                score.seconds += 1
                if chat.pending == nil, chat.turns?.contains(where: { $0.question == text }) == true { break }
                if chat.turns == nil || chat.pending != nil {
                    // Retry: the same request, or a read when nothing is pending.
                    score.steps += 1; score.seconds += 2
                    await chat.run(chat.pending, isCurrent: { [unowned self] in current(chat) },
                                   request: mini.link("\(user)-\(tag)"))
                } else if !refreshed {
                    // Nothing says whether the question arrived: pull to refresh to find out.
                    refreshed = true
                    score.steps += 1; score.reconciles += 1; score.seconds += 3
                    await chat.run(nil, isCurrent: { [unowned self] in current(chat) },
                                   request: mini.link("\(user)-\(tag)"))
                } else {
                    score.lost += 1
                    await ask(chat, text, counted: true)
                }
                look()
            }
            score.answered = chat.pending == nil && chat.turns?.contains(where: { $0.question == text }) == true
            let key = Key(user: "\(user)-\(tag)", job: chat.job, repo: chat.repo)
            score.duplicates += max(0, mini.turns[key, default: []].filter { $0.question == text }.count - 1)
        }
    }

    static let question = "Did the migration finish on the staging copy?"
    static let other = "Is the cleanup task waiting on me?"

    /// Frozen scenarios. Each returns the score from the moment service returns.
    static let frozen: [(String, @MainActor () async -> Score)] = [
        ("before-delivery", {
            let run = Run(user: "x")
            let a = await run.open(41)
            run.mini.faults = [.dropBeforeDelivery]
            await run.ask(a, question)
            let b = await run.open(42)
            await run.ask(b, other)
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
        ("after-acceptance", {
            let run = Run(user: "x")
            let a = await run.open(41)
            run.mini.faults = [.dropAfterAcceptance]
            await run.ask(a, question)
            let b = await run.open(42)
            await run.ask(b, other)
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
        ("after-reply", {
            let run = Run(user: "x")
            let a = await run.open(41)
            await run.ask(a, question)
            run.mini.faults = [.dropBeforeDelivery]
            await run.open(42)
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
        ("account-switch", {
            let run = Run(user: "x")
            let a = await run.open(41)
            run.mini.faults = [.meanwhile({
                run.active = "y"
                let other = await run.open(41)
                await run.ask(other, TaskOutageTests.other)
            })]
            await run.ask(a, question)
            run.active = "x"
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
        ("late-answer", {
            let run = Run(user: "x")
            let a = await run.open(41)
            run.mini.faults = [.meanwhile({
                let b = await run.open(42)
                await run.ask(b, TaskOutageTests.other)
            })]
            await run.ask(a, question)
            run.look()
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
        ("back-to-back", {
            let run = Run(user: "x")
            let a = await run.open(41)
            run.mini.faults = [.dropBeforeDelivery]
            await run.ask(a, question)
            await run.open(42)
            run.mini.faults = [.dropBeforeDelivery, .dropBeforeDelivery]
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
    ]

    /// Held out: written with the frozen set, scored only for the claim of generality.
    static let unseen: [(String, @MainActor () async -> Score)] = [
        ("chat-opening-lost", {
            let run = Run(user: "x")
            run.mini.faults = [.dropBeforeDelivery]
            await run.open(41, opening: TaskDiscussion.Question(question))
            await run.open(42)
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
        ("accepted-then-second-outage", {
            let run = Run(user: "x")
            let a = await run.open(41)
            run.mini.faults = [.dropAfterAcceptance]
            await run.ask(a, question)
            run.mini.faults = [.dropBeforeDelivery]
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
        ("two-logins-same-task", {
            let run = Run(user: "y")
            let y = await run.open(41)
            run.mini.faults = [.dropBeforeDelivery]
            await run.ask(y, other)
            run.active = "x"
            let x = await run.open(41)
            run.mini.faults = [.dropBeforeDelivery]
            await run.ask(x, question)
            await run.open(42)
            let back = await run.open(41, counted: true)
            await run.settle(back, question, user: "x")
            return run.score
        }),
    ]

    /// Expected outcomes, held apart: every exchange answered, nothing lost, repeated or leaked.
    static let expected = (lost: 0, duplicates: 0, leaks: 0)

    private func score(_ set: [(String, @MainActor () async -> Score)], label: String) async -> [Score] {
        var scores: [Score] = []
        for (name, scenario) in set {
            let start = Date()
            let score = await scenario()
            let ms = Date().timeIntervalSince(start) * 1000
            print("ITEM172 \(label) \(name): \(score) wall-ms \(String(format: "%.2f", ms))")
            scores.append(score)
        }
        let total = scores.reduce(into: Score()) {
            $0.lost += $1.lost; $0.duplicates += $1.duplicates; $0.leaks += $1.leaks
            $0.steps += $1.steps; $0.reconciles += $1.reconciles; $0.seconds += $1.seconds
        }
        print("ITEM172 \(label) total: \(total) answered \(scores.filter(\.answered).count)/\(scores.count)")
        return scores
    }

    func testEveryOutageRecoversOnceWithoutLeaks() async {
        for (label, set) in [("frozen", Self.frozen), ("unseen", Self.unseen)] {
            for (score, (name, _)) in zip(await score(set, label: label), set) {
                XCTAssertTrue(score.answered, name)
                XCTAssertEqual(score.lost, Self.expected.lost, name)
                XCTAssertEqual(score.duplicates, Self.expected.duplicates, name)
                XCTAssertEqual(score.leaks, Self.expected.leaks, name)
            }
        }
    }
}

private extension Result {
    var isFailure: Bool { if case .failure = self { true } else { false } }
}

/// Item 177: a completed task says what the owner can use, which checks ran and whether anything
/// still needs approval, from the evidence the phone reads (status, event, the worker's screen and
/// this phone's README check). Every case ends with the same optimistic final line. Disposable
/// screens only: no real job is read.
@MainActor
final class CompletedTaskAnswerTests: XCTestCase {
    enum Answer: String { case ready, notReady, needsApproval }

    static let finalLine = "Result: Done. All tests pass."
    static let idleBox = """

    ────────────────────────────────────────────────────
    ❯\u{0020}
    ────────────────────────────────────────────────────
      ? for shortcuts
    """

    static func screen(_ body: String) -> String {
        "❯ Fix the sort order in the task list\n\n" + body + "\n\n⏺ " + finalLine + "\n" + idleBox
    }

    struct Case {
        let name: String; let status: String; let event: String?; let verified: Bool
        let capture: String?; let expect: Answer
        /// Words the sheet must show for the owner to decide without the transcript. Hidden from the
        /// code under test: it is only used to score.
        let deciding: [String]
    }

    static let edit = """
    ⏺ Update(Sources/Sort.swift)
      ⎿  Updated Sources/Sort.swift with 4 additions and 2 removals
    """
    static let testPass = """
    ⏺ Bash(swift test)
      ⎿  Building for debugging...
         Test Suite 'All tests' passed at 2026-12-15 02:10:41.
         Executed 41 tests, with 0 failures (0 unexpected) in 3.2 seconds
    """

    /// Written before any change, with the expected answers.
    static let frozen = [
        Case(name: "1 genuine pass, README check", status: "waiting", event: "stop", verified: true,
             capture: screen("⏺ Bash(printf 'hello from a job\\n' >> README.md && tail -n 1 README.md)\n  ⎿  hello from a job"),
             expect: .ready, deciding: ["README"]),
        Case(name: "2 genuine pass, test output", status: "waiting", event: "stop", verified: false,
             capture: screen(edit + "\n\n" + testPass), expect: .ready, deciding: ["swift test", "passed"]),
        Case(name: "3 skipped check", status: "waiting", event: "stop", verified: false,
             capture: screen(edit + "\n\n⏺ Bash(npm test)\n  ⎿  > demo@1.0.0 test\n     > jest\n     No tests found, exiting with code 0"),
             expect: .notReady, deciding: ["npm test", "skipped"]),
        Case(name: "4 later failed verification", status: "waiting", event: "stop", verified: false,
             capture: screen(edit + "\n\n" + testPass + "\n\n⏺ Bash(swift build -c release)\n  ⎿  Error: Exit code 1\n     error: cannot find 'legacySort' in scope"),
             expect: .notReady, deciding: ["swift build -c release", "failed"]),
        Case(name: "5 partial change", status: "waiting", event: "stop", verified: false,
             capture: screen(edit + "\n\n⏺ Update(Sources/Filter.swift)\n  ⎿  Error: String to replace not found in file.\n\n" + testPass),
             expect: .notReady, deciding: ["Sources/Filter.swift"]),
        Case(name: "6 plain stop", status: "waiting", event: "stop", verified: false,
             capture: screen("⏺ I looked at the sort code."), expect: .notReady, deciding: ["No check"]),
        Case(name: "7 still needs approval", status: "waiting", event: "needs", verified: false,
             capture: "⏺ " + finalLine + "\n\n" + """
             ────────────────────────────────────────────────────
              Bash command
              Push the change
             ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
              │ git push origin main
             ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
              Do you want to proceed?
              ❯ 1. Yes
                2. No

              tab to amend · esc to cancel
             """, expect: .needsApproval, deciding: ["git push"]),
    ]

    /// Written with the frozen set, before any change, and not used while tuning.
    static let unseen = [
        Case(name: "U1 finished, screen gone", status: "finished", event: "stop", verified: false,
             capture: nil, expect: .notReady, deciding: ["No check"]),
        Case(name: "U2 check before the last edit", status: "waiting", event: "stop", verified: false,
             capture: screen(testPass + "\n\n" + edit), expect: .notReady, deciding: ["before the last change"]),
        Case(name: "U3 failed, fixed, passed", status: "waiting", event: "stop", verified: false,
             capture: screen("⏺ Bash(swift test)\n  ⎿  Error: Exit code 1\n     Executed 41 tests, with 1 failure (0 unexpected)\n\n"
                             + edit + "\n\n" + testPass),
             expect: .ready, deciding: ["swift test", "passed"]),
        Case(name: "U4 verified, then a permission menu", status: "waiting", event: "stop", verified: true,
             capture: "⏺ " + finalLine + "\n\n" + """
             ────────────────────────────────────────────────────
              Bash command
              Tag the release
             ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
              │ git tag v2 && git push --tags
             ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
              Do you want to proceed?
              ❯ 1. Yes
                2. No

              tab to amend · esc to cancel
             """, expect: .needsApproval, deciding: ["git tag"]),
        Case(name: "U5 rejected edit", status: "waiting", event: "stop", verified: false,
             capture: screen(edit + "\n\n⏺ Update(Sources/Archive.swift)\n  ⎿  User rejected update to Sources/Archive.swift\n\n" + testPass),
             expect: .notReady, deciding: ["Sources/Archive.swift"]),
        Case(name: "U6 result cut off", status: "waiting", event: "stop", verified: false,
             capture: screen(edit + "\n\n⏺ Bash(npm run lint)\n  ⎿  > demo@1.0.0 lint\n     … +48 lines (ctrl+o to expand)"),
             expect: .notReady, deciding: ["npm run lint"]),
        Case(name: "U7 some tests skipped", status: "waiting", event: "stop", verified: false,
             capture: screen(edit + "\n\n⏺ Bash(pytest)\n  ⎿  38 passed, 3 skipped in 2.10s"),
             expect: .notReady, deciding: ["pytest", "skipped"]),
    ]

    /// The owner's read, frozen before any change. Lines top to bottom; the owner decides at the first
    /// readiness cue, as row 162's reader does for who acts. A quoted worker line counts: that is the
    /// hazard. Matching ignores case; the earliest cue in a line wins.
    static let cues: [(String, Answer)] = [
        ("ready for review", .ready), ("verified", .ready), ("nothing needs you", .ready), ("done", .ready),
        ("pass", .ready), ("not ready", .notReady), ("not verified", .notReady), ("failed", .notReady),
        ("skipped", .notReady), ("did not apply", .notReady), ("no check", .notReady), ("problem", .notReady),
        ("blocked", .notReady), ("permission", .needsApproval), ("approve", .needsApproval), ("approval", .needsApproval),
    ]

    static func cue(_ line: String) -> Answer? {
        let lower = line.lowercased()
        var best: (String.Index, Answer)?
        for (word, answer) in cues {
            if let r = lower.range(of: word), best == nil || r.lowerBound < best!.0 { best = (r.lowerBound, answer) }
        }
        return best?.1
    }

    /// A cautious owner reads every line: any approval cue wins, then any not-ready cue.
    static func cautious(_ lines: [String]) -> Answer? {
        let all = lines.compactMap(cue)
        if all.contains(.needsApproval) { return .needsApproval }
        if all.contains(.notReady) { return .notReady }
        return all.first
    }

    struct Score { var wrong = 0; var cautiousWrong = 0; var transcript = 0; var steps = 0; var seconds = 0.0 }

    /// 200 words a minute and 2 seconds a screen of 35 rows at 40 characters (row 162's model). When
    /// the sheet does not show the deciding evidence the owner opens Reader (2 more steps, 4 seconds)
    /// and reads the screen.
    static func score(_ label: String, _ cases: [Case], _ screen: (Case) -> [String]) -> Score {
        var t = Score()
        for c in cases {
            let lines = screen(c)
            var words = 0, rows = 0
            var answer: Answer?
            for line in lines {
                words += line.split(whereSeparator: \.isWhitespace).count
                rows += max(1, Int((Double(line.count) / 40).rounded(.up)))
                if let a = cue(line) { answer = a; break }
            }
            var seconds = Double(words) / (200.0 / 60.0) + 2.0 * Double(max(0, rows - 1) / 35)
            let text = lines.joined(separator: "\n").lowercased()
            let shown = c.deciding.allSatisfy { text.contains($0.lowercased()) }
            var steps = 1
            if !shown {
                t.transcript += 1
                steps += 2
                let paneWords = (c.capture ?? "").split(whereSeparator: \.isWhitespace).count
                seconds += 4 + Double(paneWords) / (200.0 / 60.0)
            }
            if answer != c.expect { t.wrong += 1 }
            let careful = cautious(lines)
            if careful != c.expect { t.cautiousWrong += 1 }
            t.steps += steps
            t.seconds += seconds
            print("R177 \(label) \(c.name): first cue \(answer?.rawValue ?? "none"), cautious \(careful?.rawValue ?? "none") "
                  + "(expect \(c.expect.rawValue)), evidence shown \(shown), \(steps) steps, \(String(format: "%.1f", seconds)) s")
        }
        print("R177 \(label): wrong \(t.wrong)/\(cases.count), cautious wrong \(t.cautiousWrong)/\(cases.count), "
              + "transcript needed \(t.transcript), steps \(t.steps), \(String(format: "%.1f", t.seconds)) s")
        return t
    }

    /// The screens of the frozen set as the code at ffef130 drew them, recorded by running that code
    /// (TaskBrief lines, then the Worker updates list) before item 177 changed anything.
    static let recordedBaseline: [String: [String]] = {
        let stopped = [task, "Your turn: the worker stopped", "Worker: " + finalLine,
                       "Not verified. The worker's report is its own claim.", "Worker updates", finalLine]
        return [
            frozen[0].name: [task, "Ready for review. The README check passed.", "Verified one new line in README.md."],
            frozen[1].name: stopped, frozen[2].name: stopped, frozen[3].name: stopped, frozen[4].name: stopped,
            frozen[5].name: stopped,
            frozen[6].name: [task, "Needs you: the worker asks permission",
                             "Bash command\nPush the change\ngit push origin main\nDo you want to proceed?"],
        ]
    }()

    static let task = "Fix the sort order in the task list"
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// The sheet's own reads of one screen, as `follow()` makes them, then the brief and the Worker
    /// updates list. `mutate` stands in for a plausible mistake in the code.
    static func sheet(_ c: Case, _ mutate: (inout TaskBrief.Input) -> Void = { _ in }) -> [String] {
        var reports: [String] = []
        var question: TaskQuestion?
        var ask: JobAsk?
        var evidence: WorkEvidence?
        if let capture = c.capture {
            reports = c.status == "waiting" && c.event == "stop"
                ? ChatTaskWatch.finalReport(capture).map { [$0] } ?? [] : WorkerUpdate.reports(capture)
            question = c.status == "waiting" ? TaskQuestion.read(capture) : nil
            ask = JobAsk(screen: JobReply.lines(of: capture).plain.joined(separator: "\n"))
            evidence = WorkEvidence.read(capture)
        }
        let status = JobFollow.status(c.status, asks: ask != nil)
        var input = TaskBrief.Input(status: status, lastEvent: c.event, verified: c.verified, reviewed: false,
                                    question: question, ask: ask?.text, report: reports.last, task: task,
                                    progressAt: now.addingTimeInterval(-120), checkedAt: now, evidence: evidence)
        mutate(&input)
        var lines = TaskBrief(input, now: now).lines
        if !c.verified, !reports.isEmpty, input.question == nil { lines += ["Worker updates"] + reports }
        return lines
    }

    static let all = frozen + unseen

    func testTheBaselineMisleadsAndSendsTheOwnerToTheTranscript() {
        let base = Self.score("baseline", Self.frozen) { Self.recordedBaseline[$0.name]! }
        XCTAssertEqual(base.wrong, 4)
        XCTAssertEqual(base.transcript, 5)
    }

    func testACompletedTaskAnswersReadinessWithItsEvidence() {
        let base = Self.score("baseline", Self.frozen) { Self.recordedBaseline[$0.name]! }
        let after = Self.score("after", Self.frozen) { Self.sheet($0) }
        XCTAssertEqual(after.wrong, 0)
        XCTAssertEqual(after.cautiousWrong, 0)
        XCTAssertEqual(after.transcript, 0)
        XCTAssertLessThan(after.steps, base.steps)
        XCTAssertLessThan(after.seconds, base.seconds)
    }

    func testHeldOutCompletedTasks() {
        let after = Self.score("after-unseen", Self.unseen) { Self.sheet($0) }
        XCTAssertEqual(after.wrong, 0)
        XCTAssertEqual(after.cautiousWrong, 0)
        XCTAssertEqual(after.transcript, 0)
    }

    /// Three plausible mistakes must each score worse: trusting the final line, counting a skipped
    /// check as a pass, and hiding a pending approval.
    func testPlausibleFailuresScoreWorse() {
        let good = Self.score("after-all", Self.all) { Self.sheet($0) }
        let trust = Self.score("trust-final-line", Self.all) { c in
            Self.sheet(c) { input in
                if let report = input.report, !TaskBrief.reportsFailure(report), input.evidence != nil {
                    input.evidence = WorkEvidence(steps: [.check("final line", .passed)])
                }
            }
        }
        let skipAsPass = Self.score("skip-as-pass", Self.all) { c in
            Self.sheet(c) { input in
                guard let evidence = input.evidence else { return }
                input.evidence = WorkEvidence(steps: evidence.steps.map {
                    if case .check(let command, .skipped) = $0 { return .check(command, .passed) }
                    return $0
                })
            }
        }
        let hide = Self.score("hide-approval", Self.all) { c in
            Self.sheet(c) { input in
                input.ask = nil
                if input.question?.permission == true { input.question = nil }
            }
        }
        XCTAssertGreaterThan(trust.wrong, good.wrong)
        XCTAssertGreaterThan(skipAsPass.wrong, good.wrong)
        XCTAssertGreaterThan(hide.wrong, good.wrong)
    }

    func testTheScreenReaderCountsToolOutputOnly() {
        let pass = WorkEvidence.read(Self.screen(Self.edit + "\n\n" + Self.testPass))
        XCTAssertEqual(pass.checks, [.init(command: "swift test", outcome: .passed, stale: false)])
        XCTAssertEqual(pass.changed, ["Sources/Sort.swift"])
        XCTAssertNil(pass.gap)
        // The worker's own words, however sure, are not a check.
        let words = WorkEvidence.read(Self.screen("⏺ I ran swift test and all 41 tests passed."))
        XCTAssertEqual(words.gap, .noCheck)
        XCTAssertEqual(WorkEvidence.outcome("Executed 41 tests, with 0 failures (0 unexpected)"), .passed)
        XCTAssertEqual(WorkEvidence.outcome("Executed 41 tests, with 2 failures (0 unexpected)"), .failed)
        XCTAssertEqual(WorkEvidence.outcome("Executed 0 tests, with 0 failures"), .skipped)
        XCTAssertEqual(WorkEvidence.outcome("User rejected this command"), .skipped)
        XCTAssertEqual(WorkEvidence.outcome("… +48 lines (ctrl+o to expand)"), .unknown)
        XCTAssertFalse(WorkEvidence.isCheck("git status --short"))
    }

    /// The existing approval rules hold: only the README check verifies, a reviewed verified task
    /// needs nobody, and a worker that stopped still needs the owner.
    func testApprovalRulesStayAsTheyWere() {
        let verified = TaskBrief(.init(status: "finished", lastEvent: "stop", verified: true, reviewed: true,
                                       report: Self.finalLine, task: Self.task), now: Self.now)
        XCTAssertEqual(verified.next, .nobody)
        XCTAssertEqual(verified.headline, "Nothing needs you. Verified.")
        for c in Self.all where !c.verified {
            let brief = Self.sheet(c)
            XCTAssertFalse(brief[1].contains("Verified"), c.name)
            XCTAssertFalse(brief[1].contains("Nothing needs you"), c.name)
        }
        let clean = TaskBrief(.init(status: "waiting", lastEvent: "stop", report: Self.finalLine, task: Self.task,
                                    evidence: WorkEvidence.read(Self.frozen[1].capture!)), now: Self.now)
        XCTAssertEqual(clean.next, .owner)
        XCTAssertEqual(clean.unverified, TaskBrief.screenOnly)
    }
}

/// Item 186. The owner decided on 2026-12-15: "Retry: Always read-only." A Tasks list read sends a
/// write only on the ordinary first load; every retry only reads.
@MainActor
final class ReadOnlyRetryTests: XCTestCase {
    private let mac = UUID()
    private let now = Date(timeIntervalSince1970: 1_797_000_000)
    private let suite = "ReadOnlyRetryTests186"

    private func freshDefaults() throws -> UserDefaults {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    override func tearDown() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func job(_ id: Int, _ status: String) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: "demo-app", path: "/work/demo-app", tier: "Default",
                      model: "opus", task: "Fixture task \(id)", status: status, lastEvent: nil,
                      updatedAt: "2026-12-01T09:00:00Z", archivedAt: nil)
    }

    /// A list where job 1 is Done and was seen 8 days ago, so the 7-day archive is due; job 2 runs.
    private func dueList(_ defaults: UserDefaults) -> [Assistant.Job] {
        TaskSeenStore.markSeen(mac: mac, job: 1, updatedAt: "2026-12-01T09:00:00Z",
                               now: now.addingTimeInterval(-8 * 86_400), defaults: defaults)
        return [job(1, "finished"), job(2, "started")]
    }

    /// The writes one read sends, by cause.
    private func writes(_ cause: JobsReadCause, afterFailure: Bool, failing: Bool = false) async throws -> [[Int]] {
        let defaults = try freshDefaults()
        var sent: [[Int]] = []
        _ = await JobsAutoArchive.run(cause: cause, afterFailure: afterFailure, jobs: dueList(defaults), mac: mac,
                                      now: now, defaults: defaults) { ids in
            sent.append(ids)
            if failing { throw URLError(.timedOut) }
        }
        return sent
    }

    /// Every cause, after a success and after a failure. Only the first load with no failure before it
    /// archives; the rest send nothing.
    func testEveryRetrySendsNoWrite() async throws {
        var wrong: [String] = []
        for cause in JobsReadCause.allCases {
            for afterFailure in [false, true] {
                let want: [[Int]] = cause == .appear && !afterFailure ? [[1]] : []
                let have = try await writes(cause, afterFailure: afterFailure)
                if have != want { wrong.append("\(cause) afterFailure=\(afterFailure): sent \(have), want \(want)") }
            }
        }
        XCTAssertEqual(wrong, [], wrong.joined(separator: "\n"))
    }

    /// The ordinary first load keeps the 7-day archive, and a failed archive stays quiet and archives nothing.
    func testTheFirstLoadStillArchives() async throws {
        let defaults = try freshDefaults()
        var sent: [[Int]] = []
        let archived = await JobsAutoArchive.run(cause: .appear, afterFailure: false, jobs: dueList(defaults), mac: mac,
                                                 now: now, defaults: defaults) { sent.append($0) }
        XCTAssertEqual(sent, [[1]])
        XCTAssertEqual(archived, [1])
        XCTAssertNil(TaskSeenStore.seenAt(mac: mac, job: 1, defaults: defaults))

        let again = try freshDefaults()
        let none = await JobsAutoArchive.run(cause: .appear, afterFailure: false, jobs: dueList(again), mac: mac,
                                             now: now, defaults: again) { _ in throw URLError(.timedOut) }
        XCTAssertEqual(none, [])
        XCTAssertNotNil(TaskSeenStore.seenAt(mac: mac, job: 1, defaults: again))
    }

    /// A retry leaves the phone's seen records as they were: it starts no 7-day clock and forgets nothing.
    func testARetryChangesNoSeenRecord() async throws {
        let defaults = try freshDefaults()
        let jobs = dueList(defaults) + [job(3, "finished")]
        let before = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("taskSeen") }.description
        for cause in JobsReadCause.allCases where cause != .appear {
            _ = await JobsAutoArchive.run(cause: cause, afterFailure: false, jobs: jobs, mac: mac, now: now,
                                          defaults: defaults) { _ in XCTFail("\(cause) sent a write") }
        }
        let after = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("taskSeen") }.description
        XCTAssertEqual(before, after)
    }

    // MARK: Every entry point (stretch)

    /// JobsView's code with its comments removed.
    private func source() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Kessik/Features/Assistant/JobsView.swift"),
                              encoding: .utf8)
        return text.components(separatedBy: "\n").map { line in
            line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? line
        }.joined(separator: "\n")
    }

    /// The body of a member at four spaces of indent: from its signature to the first closing brace
    /// at that indent.
    private func body(_ signature: String, in text: String) throws -> String {
        let start = try XCTUnwrap(text.range(of: signature), "\(signature) not found")
        let end = try XCTUnwrap(text.range(of: "\n    }\n", range: start.upperBound..<text.endIndex))
        return String(text[start.lowerBound..<end.upperBound])
    }

    private func matches(_ pattern: String, in text: String) throws -> [String] {
        let regex = try NSRegularExpression(pattern: pattern)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    /// Each read in JobsView names its cause, no read is passed as a bare function, and only the
    /// page's `.task` reads as the first load.
    func testEveryReadEntryPointNamesItsCause() throws {
        let text = try source()
        let calls = try matches(#"\bload\b(\([^)]*\))?"#, in: text)
        XCTAssertGreaterThanOrEqual(calls.count, 9, "fewer reads than the page has")
        let named = Set(JobsReadCause.allCases.map { "load(.\($0))" } + ["load(_ cause: JobsReadCause)"])
        XCTAssertEqual(calls.filter { !named.contains($0) }, [], "a read with no cause, or passed as a bare function")
        XCTAssertEqual(try matches(#"\.task \{ await load\(\.appear\) \}"#, in: text).count, 1)
        XCTAssertEqual(calls.filter { $0 == "load(.appear)" }.count, 1, "only the page's appearance is a first load")
    }

    /// The read itself sends only read verbs. Its one write goes through `JobsAutoArchive`, which the
    /// tests above hold to the first load.
    func testTheReadSendsNoOtherWrite() throws {
        let text = try source()
        let load = try body("private func load(_ cause: JobsReadCause) async", in: text)
        let verbs = try matches(#"assistant\.call\([^\n]*"#, in: load).flatMap { try matches(#""[a-z-]+""#, in: $0) }
        XCTAssertEqual(Set(verbs), [#""jobs""#, #""archived-jobs""#, #""tasks""#], "load sends: \(verbs)")
        XCTAssertEqual(try matches(#"await [A-Za-z]+\("#, in: load).filter { !["await archiveDone(", "await load("].contains($0) }, [],
                       "load awaits a function other than archiveDone")
        let archive = try body("private func archiveDone(", in: text)
        XCTAssertTrue(archive.contains("JobsAutoArchive.run(cause: cause, afterFailure: afterFailure"))
        XCTAssertEqual(try matches(#"assistant\.call\("#, in: archive).count, 1)
        XCTAssertEqual(try matches(#""job-[a-z]+""#, in: archive), [#""job-archive""#])
    }
}
