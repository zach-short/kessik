import XCTest
@testable import Kessik

/// Item 128: task notices in the primary chat and the answer target pill.
///
/// `AnswerSim` drives the same two pieces ChatView uses (`AnswerPillState` for the pill and
/// `AnswerRoute.decide` for the send) through the events of a real session: job lists and pane
/// reads arriving, the owner typing, tapping Answer or the x, the app relaunching, and the send
/// with the fresh job read ChatView takes at the press. The frozen cases below were written, with
/// their expected destinations, before the pill code ran.
@MainActor
final class TaskLineTests: XCTestCase {

    // MARK: Fixtures

    static func job(_ id: Int, _ task: String, status: String = "waiting", event: String? = "stop",
                    at: String = "2026-12-16T10:00:00Z", repo: String = "kessik",
                    session: String? = nil, archived: String? = nil) -> Assistant.Job {
        Assistant.Job(id: id, session: session ?? "job-\(id)", repo: repo, path: "/work/\(repo)", tier: "Default",
                      model: "opus", task: task, status: status, lastEvent: event, updatedAt: at, archivedAt: archived)
    }

    /// Two waiting tasks with nearly the same title, as in the hardest case.
    static let a = job(41, "Fix the login button color", at: "2026-12-16T10:00:00Z")
    static let b = job(42, "Fix the login button colour on iPad", at: "2026-12-16T10:05:00Z")

    static func with(_ j: Assistant.Job, status: String? = nil, event: String?? = nil, at: String? = nil,
                     task: String? = nil, archived: String?? = nil) -> Assistant.Job {
        var copy = j
        if let status { copy.status = status }
        if let event { copy.lastEvent = event }
        if let at { copy.updatedAt = at }
        if let task { copy.task = task }
        if let archived { copy.archivedAt = archived }
        return copy
    }

    // MARK: Simulation

    enum Dest: Equatable, CustomStringConvertible {
        case task(Int)
        case chat
        case refused
        /// Main only: a read-only task discussion (items 161 and 187). It never reaches a worker.
        case discussion

        var description: String {
            switch self {
            case .task(let id): "task \(id)"
            case .chat: "chat"
            case .refused: "refused"
            case .discussion: "discussion"
            }
        }
    }

    enum Step {
        /// A job list and pane read arrive: the jobs, and which ones show a plain question or a
        /// permission prompt in their pane.
        case data([Assistant.Job], plain: Set<Int>, permission: Set<Int> = [])
        case type(String)
        case clearX
        case choose(Int)
        /// The app is closed and opened again: the draft is gone, the pill state is loaded.
        case relaunch
    }

    struct Case {
        var name: String
        var steps: [Step]
        var text: String
        /// The job list the press reads. Nil: the read failed.
        var fresh: [Assistant.Job]?
        var fromComposer = true
        var expect: Dest
    }

    struct AnswerSim {
        var state = AnswerPillState()
        var draft = ""
        var jobs: [Assistant.Job] = []
        var plain: Set<Int> = []
        var permission: Set<Int> = []
        let defaults: UserDefaults
        let account = AssistantListAccount(nil, "agent")

        var answerable: [Assistant.Job] {
            AnswerPillState.answerable(jobs) { job in
                if permission.contains(job.id) { return TaskQuestion(title: "Allow edit?", permission: true) }
                return plain.contains(job.id) ? TaskQuestion(title: "Which color?") : nil
            }
        }

        mutating func refresh() { state.refresh(answerable: answerable, composing: !draft.isEmpty) }

        mutating func apply(_ step: Step) {
            switch step {
            case .data(let list, let p, let q):
                jobs = list; plain = p; permission = q
                refresh()
            case .type(let text):
                draft = text
                refresh()
            case .clearX:
                state.clear(also: answerable)
                refresh()
            case .choose(let id):
                state.choose(id, answerable: answerable)
            case .relaunch:
                state.save(account, defaults: defaults)
                state = AnswerPillState.load(account, defaults: defaults)
                draft = ""
                jobs = []; plain = []; permission = []
            }
            state.save(account, defaults: defaults)
        }

        /// The press: the pill on screen is read first, then the fresh list decides.
        mutating func send(_ text: String, fresh: [Assistant.Job]?, fromComposer: Bool) -> (Dest, AnswerRoute) {
            let pill = state.pill
            let live = state.live(answerable)
            draft = ""
            let needsRead = AnswerRoute.targets(pill, fromComposer: fromComposer)
            let route = AnswerRoute.decide(pill: pill, shownLive: live, fromComposer: fromComposer, text: text,
                                           fresh: needsRead ? fresh : [])
            switch route {
            case .chat: return (.chat, route)
            case .refuse: return (.refused, route)
            case .answer(let job, _):
                state.clear()
                return (.task(job.id), route)
            }
        }
    }

    func run(_ c: Case) -> (Dest, AnswerRoute) {
        let suite = "TaskLineTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var sim = AnswerSim(defaults: defaults)
        for step in c.steps { sim.apply(step) }
        if !c.text.isEmpty, sim.draft.isEmpty { sim.apply(.type(c.text)) }
        return sim.send(c.text, fresh: c.fresh, fromComposer: c.fromComposer)
    }

    /// Main before item 128: no pill. A composer send goes to the read-only discussion when item
    /// 161 or 187 matches it, else to the chat. Nothing reaches a worker from the chat box.
    func mainDestination(_ c: Case) -> Dest {
        var jobs: [Assistant.Job] = []
        for step in c.steps { if case .data(let list, _, _) = step { jobs = list } }
        if NamedWorkerRequest(c.text) != nil { return .discussion }
        switch LooseTaskRoute.of(c.text, root: true, fromComposer: c.fromComposer, jobs: jobs, messages: [],
                                 lastAsked: nil, boardRead: nil) {
        case .chat: return .chat
        case .taskAsk, .choose: return .discussion
        }
    }

    // MARK: Frozen routing cases (written before the pill code ran)

    static let a2 = with(a, at: "2026-12-16T10:30:00Z")
    static let both = Step.data([a, b], plain: [41, 42])

    static let frozen: [Case] = [
        Case(name: "F01 one plain question, send answers it", steps: [.data([a], plain: [41])],
             text: "Use the brand blue", fresh: [a], expect: .task(41)),
        Case(name: "F02 nothing waits, send goes to chat", steps: [.data([with(a, status: "started", event: "started")], plain: [])],
             text: "What is on my calendar", fresh: nil, expect: .chat),
        Case(name: "F03 owner clears the pill, send goes to chat", steps: [.data([a], plain: [41]), .clearX],
             text: "Remind me to call Sam", fresh: [a], expect: .chat),
        Case(name: "F04 permission prompt gives no pill", steps: [.data([a], plain: [], permission: [41])],
             text: "Yes go ahead", fresh: [a], expect: .chat),
        Case(name: "F05 needs event (not a finished turn) gives no pill", steps: [.data([with(a, event: "needs")], plain: [41])],
             text: "Yes go ahead", fresh: [with(a, event: "needs")], expect: .chat),
        Case(name: "F06 two wait, pill names the newest", steps: [both],
             text: "Use the brand blue", fresh: [a, b], expect: .task(42)),
        Case(name: "F07 two wait, owner picks the older", steps: [both, .choose(41)],
             text: "Use the brand blue", fresh: [a, b], expect: .task(41)),
        Case(name: "F08 hardest: pill task stops waiting while typing", steps: [
                both, .type("Use the brand"),
                .data([a, with(b, status: "started", event: "started", at: "2026-12-16T10:09:00Z")], plain: [41])],
             text: "Use the brand blue", fresh: [a, with(b, status: "started", event: "started", at: "2026-12-16T10:09:00Z")],
             expect: .refused),
        Case(name: "F09 hardest: picked task finishes while typing", steps: [
                both, .choose(41), .type("Ship it"),
                .data([with(a, status: "finished", event: "end", at: "2026-12-16T10:09:00Z"), b], plain: [42])],
             text: "Ship it", fresh: [with(a, status: "finished", event: "end", at: "2026-12-16T10:09:00Z"), b],
             expect: .refused),
        Case(name: "F10 a newer question while typing does not move the pill", steps: [
                .data([a], plain: [41]), .type("Use the"),
                .data([a, with(b, at: "2026-12-16T10:20:00Z")], plain: [41, 42])],
             text: "Use the brand blue", fresh: [a, with(b, at: "2026-12-16T10:20:00Z")], expect: .task(41)),
        Case(name: "F11 a question that arrives while typing shows no pill", steps: [
                .data([], plain: []), .type("What is the weather"), .data([a], plain: [41])],
             text: "What is the weather", fresh: [a], expect: .chat),
        Case(name: "F12 stale at the press: answered elsewhere, waits again", steps: [.data([a], plain: [41])],
             text: "Use the brand blue", fresh: [a2], expect: .refused),
        Case(name: "F13 answered from the sheet: now working", steps: [.data([a], plain: [41])],
             text: "Use the brand blue", fresh: [with(a, status: "started", event: "started")], expect: .refused),
        Case(name: "F14 the fresh read fails", steps: [.data([a], plain: [41])],
             text: "Use the brand blue", fresh: nil, expect: .refused),
        Case(name: "F15 a slash command never goes to the job", steps: [.data([a], plain: [41])],
             text: "/clear", fresh: [a], expect: .refused),
        Case(name: "F16 a suggestion chip goes to chat even with a pill", steps: [.data([a], plain: [41])],
             text: "Tell me more", fresh: [a], fromComposer: false, expect: .chat),
        Case(name: "F17 relaunch keeps the owner's pick", steps: [both, .choose(41), .relaunch, both],
             text: "Use the brand blue", fresh: [a, b], expect: .task(41)),
        Case(name: "F18 relaunch after the task moved on", steps: [.data([a], plain: [41]), .relaunch,
                                                                    .data([with(a, status: "finished", event: "end")], plain: [])],
             text: "Thanks", fresh: [with(a, status: "finished", event: "end")], expect: .chat),
        Case(name: "F19 relaunch keeps a cleared question cleared", steps: [.data([a], plain: [41]), .clearX, .relaunch,
                                                                             .data([a], plain: [41])],
             text: "Book a table for two", fresh: [a], expect: .chat),
        Case(name: "F20 a cleared task asks a new question", steps: [.data([a], plain: [41]), .clearX,
                                                                      .data([a2], plain: [41])],
             text: "Use the brand blue", fresh: [a2], expect: .task(41)),
        Case(name: "F21 archived waiting job gives no pill", steps: [.data([with(a, archived: "2026-12-16T09:00:00Z")], plain: [41])],
             text: "Use the brand blue", fresh: [with(a, archived: "2026-12-16T09:00:00Z")], expect: .chat),
        Case(name: "F22 a job on another session gives no pill", steps: [.data([job(43, "Tidy", session: "manual-3")], plain: [43])],
             text: "Use the brand blue", fresh: [job(43, "Tidy", session: "manual-3")], expect: .chat),
        Case(name: "F23 pick of a task with a permission prompt is ignored", steps: [
                .data([a, b], plain: [41], permission: [42]), .choose(42)],
             text: "Use the brand blue", fresh: [a, b], expect: .task(41)),
        Case(name: "F24 fresh list shows the id twice", steps: [.data([a], plain: [41])],
             text: "Use the brand blue", fresh: [a, a], expect: .refused),
        Case(name: "F25 same id, other task text", steps: [.data([a], plain: [41])],
             text: "Use the brand blue", fresh: [with(a, task: "Delete the old builds")], expect: .refused),
        Case(name: "F26 pane turns into a permission prompt while typing", steps: [
                .data([a], plain: [41]), .type("Use"), .data([a], plain: [], permission: [41])],
             text: "Use the brand blue", fresh: [a], expect: .refused),
        Case(name: "F27 owner clears while typing, send goes to chat", steps: [
                both, .type("Remind me"), .clearX],
             text: "Remind me to call Sam", fresh: [a, b], expect: .chat),
    ]

    func testFrozenCasesAfterTheChange() {
        var wrong: [String] = []
        for c in Self.frozen {
            let (dest, _) = run(c)
            if dest != c.expect { wrong.append("\(c.name): got \(dest), want \(c.expect)") }
        }
        XCTAssertEqual(wrong, [], "\(wrong.count) of \(Self.frozen.count) frozen cases routed wrong")
        XCTAssertGreaterThanOrEqual(Self.frozen.count, 20)
    }

    /// The baseline, printed for the close-out: how main (no pill) routes the same cases.
    func testFrozenCasesOnMainBaseline() {
        var wrong = 0, workerMisroutes = 0, answered = 0
        for c in Self.frozen {
            let dest = mainDestination(c)
            if dest != c.expect { wrong += 1 }
            if case .task = dest, dest != c.expect { workerMisroutes += 1 }
            if case .task = c.expect, dest == c.expect { answered += 1 }
        }
        let wanted = Self.frozen.filter { if case .task = $0.expect { true } else { false } }.count
        print("ITEM128 baseline(main): \(Self.frozen.count) cases, wrong \(wrong), worker misroutes \(workerMisroutes), answers delivered \(answered) of \(wanted)")
        var after = 0, afterMisroutes = 0, afterAnswered = 0
        for c in Self.frozen {
            let (dest, _) = run(c)
            if dest != c.expect { after += 1 }
            if case .task = dest, dest != c.expect { afterMisroutes += 1 }
            if case .task = c.expect, dest == c.expect { afterAnswered += 1 }
        }
        print("ITEM128 after: \(Self.frozen.count) cases, wrong \(after), worker misroutes \(afterMisroutes), answers delivered \(afterAnswered) of \(wanted)")
        XCTAssertEqual(workerMisroutes, 0, "main never reaches a worker from the chat box")
        XCTAssertGreaterThan(wrong, 0, "main has no answer route, so every answer case is wrong there")
    }

    // MARK: Route details

    func testRefusalSaysWhyAndNamesTheTask() {
        let c = Self.frozen.first { $0.name.hasPrefix("F08") }!
        guard case .refuse(let line) = run(c).1 else { return XCTFail("F08 must refuse") }
        XCTAssertTrue(line.contains("Fix the login button colour on iPad"), line)
        XCTAssertTrue(line.contains("Nothing was sent"), line)
        let slash = Self.frozen.first { $0.name.hasPrefix("F15") }!
        XCTAssertEqual(run(slash).1, .refuse(JobReply.TextProblem.leadingCommand.message))
    }

    func testAnswerCarriesTheCheckedTextAndTheFreshJob() {
        let pill = AnswerPill(Self.a, chosen: false)
        XCTAssertEqual(AnswerRoute.decide(pill: pill, shownLive: true, fromComposer: true, text: "  Use blue \n",
                                          fresh: [Self.b, Self.a]),
                       .answer(Self.a, "Use blue"))
        XCTAssertEqual(AnswerRoute.decide(pill: nil, shownLive: false, fromComposer: true, text: "Hi", fresh: nil), .chat)
        XCTAssertFalse(AnswerRoute.targets(pill, fromComposer: false))
        XCTAssertFalse(AnswerRoute.targets(nil, fromComposer: true))
    }

    func testPillStateSavesPerAccount() {
        let suite = "TaskLineTests.save"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let one = AssistantListAccount(nil, "agent")
        let two = AssistantListAccount(nil, "other")
        var state = AnswerPillState()
        state.choose(41, answerable: [Self.a])
        state.save(one, defaults: defaults)
        XCTAssertEqual(AnswerPillState.load(one, defaults: defaults).pill?.job, 41)
        XCTAssertNil(AnswerPillState.load(two, defaults: defaults).pill)
    }

    func testClearedListIsBounded() {
        var state = AnswerPillState()
        for i in 1...(AnswerPillState.clearedLimit + 10) {
            state.refresh(answerable: [Self.job(i, "T\(i)")], composing: false)
            state.clear()
        }
        XCTAssertEqual(state.cleared.count, AnswerPillState.clearedLimit)
    }

    // MARK: Notices

    private func decodeMessages(_ json: String) throws -> [Assistant.Message] {
        try Assistant.decoder().decode([Assistant.Message].self, from: Data(json.utf8))
    }

    func testNoticeDecodesAndBadRefsAreDropped() throws {
        let list = try decodeMessages("""
        [{"id": 1, "role": "notice", "text": "Started: A", "created_at": "2026-12-16T10:00:00Z",
          "notice": "started", "refs": [{"kind": "job", "job": 41, "thread": 9, "title": "A", "state": "working"},
                                        {"kind": "mail", "job": 2, "title": "x"}, {"kind": "job", "job": "7", "title": "y"},
                                        {"kind": "job", "job": 3, "title": "  "}, 5]},
         {"id": 2, "role": "notice", "text": "?", "created_at": "2026-12-16T10:00:00Z", "notice": "started", "refs": {"a": 1}},
         {"id": 3, "role": "assistant", "text": "Hi", "created_at": "2026-12-16T10:00:00Z"}]
        """)
        XCTAssertEqual(list.count, 3)
        XCTAssertEqual(list[0].taskNotice?.kind, .started)
        XCTAssertEqual(list[0].taskNotice?.refs, [TaskNoticeRef(job: 41, thread: 9, title: "A", state: "working")])
        XCTAssertNil(list[1].taskNotice, "a notice with no valid ref is not a task notice")
        XCTAssertNil(list[2].taskNotice)
        XCTAssertNil(list[2].refs)
    }

    private func notice(_ id: Int, _ kind: String, job: Int = 41, title: String = "Fix the login button color") -> Assistant.Message {
        var m = Assistant.Message(id: id, role: "notice", text: "server text", cardId: nil, createdAt: "2026-12-16T10:00:00Z")
        m.notice = kind
        m.refs = TaskNoticeRefs([TaskNoticeRef(job: job, thread: 9, title: title, state: nil)])
        return m
    }

    func testRowsGroupStartedNoticesAndKeepOthersApart() {
        let s1 = notice(1, "started", job: 41), s2 = notice(2, "started", job: 42)
        let user = Assistant.Message(id: 3, role: "user", text: "Ok", cardId: nil, createdAt: "2026-12-16T10:00:00Z")
        let needs = notice(4, "needs_input"), done = notice(5, "finished")
        let unknown = notice(6, "something_new")
        XCTAssertEqual(TaskChatRow.rows([s1, s2, user, needs, done, unknown]),
                       [.started([s1, s2]), .message(user), .notice(needs), .notice(done)])
        XCTAssertEqual(TaskChatRow.rows([s1, s2]).first?.id, 2)
    }

    func testNoticePhrasesAreCodeBuilt() {
        XCTAssertEqual(TaskNoticeKind.needsInput.phrase, "needs your input.")
        XCTAssertEqual(TaskNoticeKind.ready.phrase, "finished its turn and waits for you.")
        XCTAssertEqual(TaskNoticeKind.finished.phrase, "finished.")
        XCTAssertEqual(TaskNoticeKind.failed.phrase, "could not start.")
    }

    func testANoticeRepresentsItsWaitingTask() {
        let waiting = [TaskItem(job: Self.a)!, TaskItem(job: Self.b)!]
        XCTAssertEqual(TaskChatRow.unrepresented(waiting, in: [notice(1, "needs_input", job: 41)]).map(\.jobID), [42])
    }
}
