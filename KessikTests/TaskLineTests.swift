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

        var isTask: Bool { if case .task = self { true } else { false } }
    }

    enum Step {
        /// A job list and pane read arrive: the jobs, and which ones show a plain question or a
        /// permission prompt in their pane.
        case data([Assistant.Job], plain: Set<Int>, permission: Set<Int> = [])
        /// The mini posts a task notice in the primary chat (default: needs input).
        case notice(Int, String = "needs_input")
        case type(String)
        case clearX
        case choose(Int)
        /// A send in the middle of the steps (its result is not scored).
        case send(String, fresh: [Assistant.Job])
        /// A page is pushed over the primary chat (Recently deleted, a project, a sheet).
        case leave
        /// The primary chat is on top again (the drawer's `aimSend` pops the page).
        case back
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
        var visibility = AnswerVisibility()
        var onTop = true
        var draft = ""
        var jobs: [Assistant.Job] = []
        var plain: Set<Int> = []
        var permission: Set<Int> = []
        var messages: [Assistant.Message] = []
        /// As ChatView's `answerReady`: false after a relaunch until a job list and pane read came.
        var ready = true
        let defaults: UserDefaults
        let account = AssistantListAccount(nil, "agent")

        var answerable: [Assistant.Job] {
            AnswerPillState.answerable(jobs) { job in
                if permission.contains(job.id) { return TaskQuestion(title: "Allow edit?", permission: true) }
                return plain.contains(job.id) ? TaskQuestion(title: "Which color?") : nil
            }
        }
        /// As ChatView's `shownPill`.
        var shown: AnswerPill? { onTop && !visibility.hiddenWhileComposing ? state.pill : nil }

        /// As ChatView's `refreshAnswerTarget`.
        mutating func refresh() {
            visibility.observe(composing: !draft.isEmpty, onTop: onTop)
            guard ready else { return }
            state.refresh(answerable: answerable, composing: !draft.isEmpty)
        }

        mutating func apply(_ step: Step) {
            switch step {
            case .data(let list, let p, let q):
                jobs = list; plain = p; permission = q
                ready = true
            case .notice(let job, let kind):
                var m = Assistant.Message(id: messages.count + 1, role: "notice", text: "", cardId: nil,
                                          createdAt: "2026-12-16T10:00:00Z")
                m.notice = TaskNoticeName(kind)
                m.refs = TaskNoticeRefs([TaskNoticeRef(job: job, thread: nil, title: "Task \(job)", state: nil)])
                messages.append(m)
            case .type(let text):
                draft = text
            case .clearX:
                // As the pill's x in ChatView.
                state.clear()
            case .choose(let id):
                // As ChatView's `chooseAnswer`: only on top, and the tap puts the pill in view.
                guard onTop else { break }
                state.choose(id, answerable: answerable)
                if state.pill?.job == id { visibility.tapped() }
            case .send(let text, let fresh):
                _ = send(text, fresh: fresh, fromComposer: true)
            case .leave:
                visibility.disappeared()
                onTop = false
            case .back:
                onTop = true
                visibility.appeared(composing: !draft.isEmpty)
            case .relaunch:
                state.save(account, defaults: defaults)
                state = AnswerPillState.load(account, defaults: defaults)
                visibility = AnswerVisibility()
                draft = ""
                jobs = []; plain = []; permission = []
                ready = false
            }
            refresh()
            state.save(account, defaults: defaults)
        }

        /// The press, as ChatView's `sendPending` and `answer`: `AnswerPress.at` from what is on
        /// screen, then `AnswerRoute.decide` with the fresh list.
        mutating func send(_ text: String, fresh: [Assistant.Job]?, fromComposer: Bool) -> (Dest, AnswerRoute) {
            if draft.isEmpty { draft = text; refresh() }
            let press = AnswerPress.at(pill: shown, shownLive: state.live(answerable), fromComposer: fromComposer,
                                       root: true, onTop: onTop, visibility: visibility)
            draft = ""
            defer { refresh() }
            guard let press else { return (.chat, .chat) }
            let route = AnswerRoute.decide(pill: press.pill, shownLive: press.shownLive, fromComposer: fromComposer,
                                           text: text, fresh: fresh)
            switch route {
            case .chat: return (.chat, route)
            case .refuse: return (.refused, route)
            case .answer(let job, _):
                // As ChatView after a send: the pill does not move to the next question.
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

    // MARK: Frozen routing cases
    // F01 to F27 were written before the pill code ran, for a pill code could set by itself. The
    // owner then chose tap-to-answer only (2026-12-16), so each expectation is now the one for a
    // pill set only by Answer, and `.notice` steps show that a notice alone sets no pill. F28 to
    // F38 were added in fix round 1 before its code ran (the x rule, home-agent text, B1). Fix
    // round 2 (review T1) gave F24 and F25 back their tap, so they reach `AnswerRoute.decide`.

    static let a2 = with(a, at: "2026-12-16T10:30:00Z")
    static let both = Step.data([a, b], plain: [41, 42])
    static let noticeBoth: [Step] = [.notice(41), .notice(42), both]

    static let frozen: [Case] = [
        Case(name: "F01 one plain question, send answers it", steps: [.notice(41), .data([a], plain: [41])],
             text: "Use the brand blue", fresh: [a], expect: .chat),
        Case(name: "F02 nothing waits, send goes to chat", steps: [.data([with(a, status: "started", event: "started")], plain: [])],
             text: "What is on my calendar", fresh: nil, expect: .chat),
        Case(name: "F03 owner clears the pill, send goes to chat", steps: [.notice(41), .data([a], plain: [41]), .clearX],
             text: "Remind me to call Sam", fresh: [a], expect: .chat),
        Case(name: "F04 permission prompt gives no pill", steps: [.notice(41), .data([a], plain: [], permission: [41])],
             text: "Yes go ahead", fresh: [a], expect: .chat),
        Case(name: "F05 needs event (not a finished turn) gives no pill", steps: [.notice(41), .data([with(a, event: "needs")], plain: [41])],
             text: "Yes go ahead", fresh: [with(a, event: "needs")], expect: .chat),
        Case(name: "F06 two wait, pill names the newest", steps: noticeBoth,
             text: "Use the brand blue", fresh: [a, b], expect: .chat),
        Case(name: "F07 two wait, owner picks the older", steps: noticeBoth + [.choose(41)],
             text: "Use the brand blue", fresh: [a, b], expect: .task(41)),
        Case(name: "F08 hardest: pill task stops waiting while typing", steps: noticeBoth + [.type("Use the brand"),
                .data([a, with(b, status: "started", event: "started", at: "2026-12-16T10:09:00Z")], plain: [41])],
             text: "Use the brand blue", fresh: [a, with(b, status: "started", event: "started", at: "2026-12-16T10:09:00Z")],
             expect: .chat),
        Case(name: "F09 hardest: picked task finishes while typing", steps: noticeBoth + [.choose(41), .type("Ship it"),
                .data([with(a, status: "finished", event: "end", at: "2026-12-16T10:09:00Z"), b], plain: [42])],
             text: "Ship it", fresh: [with(a, status: "finished", event: "end", at: "2026-12-16T10:09:00Z"), b],
             expect: .refused),
        Case(name: "F10 a newer question while typing does not move the pill", steps: [
                .notice(41), .data([a], plain: [41]), .type("Use the"),
                .notice(42), .data([a, with(b, at: "2026-12-16T10:20:00Z")], plain: [41, 42])],
             text: "Use the brand blue", fresh: [a, with(b, at: "2026-12-16T10:20:00Z")], expect: .chat),
        Case(name: "F11 a question that arrives while typing shows no pill", steps: [
                .data([], plain: []), .type("What is the weather"), .notice(41), .data([a], plain: [41])],
             text: "What is the weather", fresh: [a], expect: .chat),
        Case(name: "F12 stale at the press: answered elsewhere, waits again", steps: [.notice(41), .data([a], plain: [41])],
             text: "Use the brand blue", fresh: [a2], expect: .chat),
        Case(name: "F13 answered from the sheet: now working", steps: [.notice(41), .data([a], plain: [41])],
             text: "Use the brand blue", fresh: [with(a, status: "started", event: "started")], expect: .chat),
        Case(name: "F14 the fresh read fails", steps: [.notice(41), .data([a], plain: [41])],
             text: "Use the brand blue", fresh: nil, expect: .chat),
        Case(name: "F15 a slash command never goes to the job", steps: [.notice(41), .data([a], plain: [41])],
             text: "/clear", fresh: [a], expect: .chat),
        Case(name: "F16 a suggestion chip goes to chat even with a pill", steps: [.notice(41), .data([a], plain: [41]), .choose(41)],
             text: "Tell me more", fresh: [a], fromComposer: false, expect: .chat),
        Case(name: "F17 relaunch keeps the owner's pick", steps: noticeBoth + [.choose(41), .relaunch, both],
             text: "Use the brand blue", fresh: [a, b], expect: .task(41)),
        Case(name: "F18 relaunch after the task moved on", steps: [.notice(41), .data([a], plain: [41]), .relaunch,
                                                                    .data([with(a, status: "finished", event: "end")], plain: [])],
             text: "Thanks", fresh: [with(a, status: "finished", event: "end")], expect: .chat),
        Case(name: "F19 relaunch keeps a cleared question cleared", steps: [.notice(41), .data([a], plain: [41]), .clearX, .relaunch,
                                                                             .data([a], plain: [41])],
             text: "Book a table for two", fresh: [a], expect: .chat),
        Case(name: "F20 a cleared task asks a new question", steps: [.notice(41), .data([a], plain: [41]), .clearX,
                                                                      .notice(41), .data([a2], plain: [41])],
             text: "Use the brand blue", fresh: [a2], expect: .chat),
        Case(name: "F21 archived waiting job gives no pill", steps: [.notice(41), .data([with(a, archived: "2026-12-16T09:00:00Z")], plain: [41])],
             text: "Use the brand blue", fresh: [with(a, archived: "2026-12-16T09:00:00Z")], expect: .chat),
        Case(name: "F22 a job on another session gives no pill", steps: [.notice(43), .data([job(43, "Tidy", session: "manual-3")], plain: [43]), .choose(43)],
             text: "Use the brand blue", fresh: [job(43, "Tidy", session: "manual-3")], expect: .chat),
        Case(name: "F23 pick of a task with a permission prompt is ignored", steps: [
                .notice(42), .notice(41), .data([a, b], plain: [41], permission: [42]), .choose(42)],
             text: "Use the brand blue", fresh: [a, b], expect: .chat),
        Case(name: "F24 fresh list shows the id twice", steps: [.notice(41), .data([a], plain: [41]), .choose(41)],
             text: "Use the brand blue", fresh: [a, a], expect: .refused),
        Case(name: "F25 same id, other task text", steps: [.notice(41), .data([a], plain: [41]), .choose(41)],
             text: "Use the brand blue", fresh: [with(a, task: "Delete the old builds")], expect: .refused),
        Case(name: "F26 pane turns into a permission prompt while typing", steps: [
                .notice(41), .data([a], plain: [41]), .choose(41), .type("Use"), .data([a], plain: [], permission: [41])],
             text: "Use the brand blue", fresh: [a], expect: .refused),
        Case(name: "F27 owner clears while typing, send goes to chat", steps: noticeBoth + [.choose(42), .type("Remind me"), .clearX],
             text: "Remind me to call Sam", fresh: [a, b], expect: .chat),
        // Fix round 1.
        Case(name: "F28 newest notice is a start, not a question: no automatic pill", steps: [
                .notice(41), .notice(43, "started"), .data([a], plain: [41])],
             text: "What is on my calendar", fresh: [a], expect: .chat),
        Case(name: "F29 after an answer the pill does not move to the next question", steps: noticeBoth + [
                .choose(41), .send("Use the brand blue", fresh: [a, b])],
             text: "Book a table for two", fresh: [b], expect: .chat),
        Case(name: "F30 the x dismisses the other open question too", steps: noticeBoth + [.choose(41), .clearX],
             text: "What time is it", fresh: [a, b], expect: .chat),
        Case(name: "F31 live pill, a numbered task question for the chat", steps: [.notice(41), .data([a], plain: [41]), .choose(41)],
             text: "is task 41 done", fresh: [a], expect: .refused),
        Case(name: "F32 live pill, a close request for the chat", steps: [.notice(41), .data([a], plain: [41]), .choose(41)],
             text: "close task 7", fresh: [a], expect: .refused),
        Case(name: "F33 live pill, a lookup of waiting work", steps: [.notice(41), .data([a], plain: [41]), .choose(41)],
             text: "what is waiting for me", fresh: [a], expect: .refused),
        Case(name: "F34 automatic pill, a numbered close for the chat", steps: [.notice(41), .data([a], plain: [41])],
             text: "close task 41", fresh: [a], expect: .chat),
        Case(name: "F35 no pill, a numbered task question goes the usual way", steps: [.data([a], plain: [41])],
             text: "is task 41 done", fresh: [a], expect: .chat),
        Case(name: "F36 B1: typed on a pushed page, lands in the primary chat", steps: [
                .notice(41), .data([a], plain: [41]), .choose(41), .leave, .type("Remind me to call Sam"), .back],
             text: "Remind me to call Sam", fresh: [a], expect: .chat),
        Case(name: "F37 B1: typed with the pill, page pushed and popped before the send", steps: [
                .notice(41), .data([a], plain: [41]), .choose(41), .type("Use the brand blue"), .leave, .back],
             text: "Use the brand blue", fresh: [a], expect: .chat),
        Case(name: "F38 B1: a page came and went with an empty box", steps: [
                .notice(41), .data([a], plain: [41]), .choose(41), .leave, .back],
             text: "Use the brand blue", fresh: [a], expect: .task(41)),
        // Added after the owner's decision (tap only), before the tap-only code ran: the main
        // cases above with the pill set by Answer.
        Case(name: "F39 tapped: one plain question, send answers it", steps: [.data([a], plain: [41]), .choose(41)],
             text: "Use the brand blue", fresh: [a], expect: .task(41)),
        Case(name: "F40 hardest, tapped: the pill's task stops waiting while typing", steps: noticeBoth + [.choose(42),
                .type("Use the brand"), .data([a, with(b, status: "started", event: "started", at: "2026-12-16T10:09:00Z")], plain: [41])],
             text: "Use the brand blue", fresh: [a, with(b, status: "started", event: "started", at: "2026-12-16T10:09:00Z")],
             expect: .refused),
        Case(name: "F41 tapped: a newer question while typing does not move the pill", steps: [
                .data([a], plain: [41]), .choose(41), .type("Use the"), .notice(42),
                .data([a, with(b, at: "2026-12-16T10:20:00Z")], plain: [41, 42])],
             text: "Use the brand blue", fresh: [a, with(b, at: "2026-12-16T10:20:00Z")], expect: .task(41)),
        Case(name: "F42 tapped: answered elsewhere, waits again at the press", steps: [.data([a], plain: [41]), .choose(41)],
             text: "Use the brand blue", fresh: [a2], expect: .refused),
        Case(name: "F43 tapped: answered from the sheet, now working", steps: [.data([a], plain: [41]), .choose(41)],
             text: "Use the brand blue", fresh: [with(a, status: "started", event: "started")], expect: .refused),
        Case(name: "F44 tapped: the fresh read fails", steps: [.data([a], plain: [41]), .choose(41)],
             text: "Use the brand blue", fresh: nil, expect: .refused),
        // Added in fix round 2 (review N1) before its code ran.
        Case(name: "F45 typed away, then a tap on Answer in view: the pill routes", steps: [
                .data([a], plain: [41]), .leave, .type("Use the brand blue"), .back, .choose(41)],
             text: "Use the brand blue", fresh: [a], expect: .task(41)),
    ]

    func score(_ cases: [Case]) -> (wrong: [String], misroutes: Int, answered: Int) {
        var wrong: [String] = [], misroutes = 0, answered = 0
        for c in cases {
            let (dest, _) = run(c)
            if dest != c.expect { wrong.append("\(c.name): got \(dest), want \(c.expect)") }
            if case .task = dest, dest != c.expect { misroutes += 1 }
            if c.expect.isTask, dest == c.expect { answered += 1 }
        }
        return (wrong, misroutes, answered)
    }

    func testFrozenCasesAfterTheChange() {
        XCTAssertGreaterThanOrEqual(Self.frozen.count, 20)
        let result = score(Self.frozen)
        XCTAssertEqual(result.wrong, [], "\(result.wrong.count) of \(Self.frozen.count) frozen cases routed wrong")
    }

    /// The baseline, printed for the close-out: how main (no pill) routes the same cases.
    func testFrozenCasesOnMainBaseline() {
        var wrong = 0, misroutes = 0
        for c in Self.frozen {
            let dest = mainDestination(c)
            // A read-only discussion is the main route for "is task 41 done": count it as chat.
            let shown = dest == .discussion ? .chat : dest
            if shown != c.expect { wrong += 1 }
            if case .task = dest, dest != c.expect { misroutes += 1 }
        }
        let wanted = Self.frozen.filter(\.expect.isTask).count
        let after = score(Self.frozen)
        print("ITEM128 main: \(Self.frozen.count) cases, wrong \(wrong), worker misroutes \(misroutes), answers 0 of \(wanted)")
        print("ITEM128 after: \(Self.frozen.count) cases, wrong \(after.wrong.count), worker misroutes \(after.misroutes), answers \(after.answered) of \(wanted)")
        XCTAssertEqual(misroutes, 0)
    }

    // MARK: Route details

    func testRefusalSaysWhyAndNamesTheTask() {
        let c = Self.frozen.first { $0.name.hasPrefix("F40") }!
        guard case .refuse(let line) = run(c).1 else { return XCTFail("F40 must refuse") }
        XCTAssertTrue(line.contains("Fix the login button colour on iPad"), line)
        XCTAssertTrue(line.contains("Nothing was sent"), line)
        XCTAssertEqual(AnswerRoute.decide(pill: AnswerPill(Self.a), shownLive: true, fromComposer: true, text: "/clear",
                                          fresh: [Self.a]),
                       .refuse(JobReply.TextProblem.leadingCommand.message))
        let close = Self.frozen.first { $0.name.hasPrefix("F32") }!
        guard case .refuse(let chatLine) = run(close).1 else { return XCTFail("F32 must refuse") }
        XCTAssertTrue(chatLine.contains("Clear the target"), chatLine)
        XCTAssertTrue(chatLine.contains(Self.a.task), chatLine)
    }

    func testAnswerCarriesTheCheckedTextAndTheFreshJob() {
        let pill = AnswerPill(Self.a)
        XCTAssertEqual(AnswerRoute.decide(pill: pill, shownLive: true, fromComposer: true, text: "  Use blue \n",
                                          fresh: [Self.b, Self.a]),
                       .answer(Self.a, "Use blue"))
        XCTAssertEqual(AnswerRoute.decide(pill: nil, shownLive: false, fromComposer: true, text: "Hi", fresh: nil), .chat)
        XCTAssertFalse(AnswerRoute.targets(pill, fromComposer: false))
        // Review T1: each guard of the fresh check refuses alone (mutants R1, R2, R3).
        XCTAssertEqual(AnswerRoute.decide(pill: pill, shownLive: true, fromComposer: true, text: "Use blue", fresh: [Self.a, Self.a]),
                       .refuse(AnswerRoute.staleLine(pill)))
        XCTAssertEqual(AnswerRoute.decide(pill: pill, shownLive: true, fromComposer: true, text: "Use blue",
                                          fresh: [Self.with(Self.a, archived: "2026-12-16T11:00:00Z")]),
                       .refuse(AnswerRoute.staleLine(pill)))
        XCTAssertEqual(AnswerRoute.decide(pill: pill, shownLive: true, fromComposer: true, text: "Use blue",
                                          fresh: [Self.with(Self.a, task: "Delete the old builds")]),
                       .refuse(AnswerRoute.staleLine(pill)))
        // A chip or board choice never answers, even if a caller skips `targets` (mutant M07).
        XCTAssertEqual(AnswerRoute.decide(pill: pill, shownLive: true, fromComposer: false, text: "Use blue", fresh: [Self.a]),
                       .chat)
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
        m.notice = TaskNoticeName(kind)
        m.refs = TaskNoticeRefs([TaskNoticeRef(job: job, thread: 9, title: title, state: nil)])
        return m
    }

    func testANoticeKindThatIsNotAStringDropsOnlyTheNotice() throws {
        let list = try decodeMessages("""
        [{"id": 1, "role": "notice", "text": "x", "created_at": "2026-12-16T10:00:00Z", "notice": 5,
          "refs": [{"kind": "job", "job": 41, "title": "A"}]},
         {"id": 2, "role": "notice", "text": "x", "created_at": "2026-12-16T10:00:00Z", "notice": {"a": 1}},
         {"id": 3, "role": "assistant", "text": "Hi", "created_at": "2026-12-16T10:00:00Z"}]
        """)
        XCTAssertEqual(list.map(\.id), [1, 2, 3])
        XCTAssertNil(list[0].taskNotice)
        XCTAssertEqual(TaskChatRow.rows(list), [.message(list[2])])
    }

    // MARK: The press (review B1 and N5): the decision `sendPending` makes

    func testPressRoutesOnlyWithThePillInViewForTheWholeTyping() {
        let pill = AnswerPill(Self.a)
        var seen = AnswerVisibility()
        seen.observe(composing: true, onTop: true)
        XCTAssertEqual(AnswerPress.at(pill: pill, shownLive: true, fromComposer: true, root: true, onTop: true, visibility: seen),
                       AnswerPress(pill: pill, shownLive: true))
        XCTAssertNil(AnswerPress.at(pill: pill, shownLive: true, fromComposer: true, root: true, onTop: false, visibility: seen))
        XCTAssertNil(AnswerPress.at(pill: pill, shownLive: true, fromComposer: true, root: false, onTop: true, visibility: seen))
        XCTAssertNil(AnswerPress.at(pill: pill, shownLive: true, fromComposer: false, root: true, onTop: true, visibility: seen))
        XCTAssertNil(AnswerPress.at(pill: nil, shownLive: false, fromComposer: true, root: true, onTop: true, visibility: seen))
        var away = AnswerVisibility()
        away.observe(composing: true, onTop: false)
        XCTAssertNil(AnswerPress.at(pill: pill, shownLive: true, fromComposer: true, root: true, onTop: true, visibility: away))
        away.appeared(composing: true)
        XCTAssertTrue(away.hiddenWhileComposing, "text typed away stays unrouted after the page closes")
        away.observe(composing: false, onTop: true)
        XCTAssertFalse(away.hiddenWhileComposing, "an empty box starts clean")
        var tapped = AnswerVisibility()
        tapped.observe(composing: true, onTop: false)
        tapped.tapped()
        XCTAssertFalse(tapped.hiddenWhileComposing, "a tap on Answer in view puts the pill in view (N1)")
        var left = AnswerVisibility()
        left.disappeared()
        left.appeared(composing: false)
        XCTAssertFalse(left.hiddenWhileComposing)
    }

    func testOnlyATapMakesAPill() {
        var state = AnswerPillState()
        state.refresh(answerable: [Self.a, Self.b], composing: false)
        XCTAssertNil(state.pill, "no automatic pill (owner, 2026-12-16)")
        state.choose(42, answerable: [Self.a, Self.b])
        XCTAssertEqual(state.pill?.job, 42)
        state.refresh(answerable: [Self.a], composing: true)
        XCTAssertEqual(state.pill?.job, 42, "a stale pill stays while the owner types")
        state.refresh(answerable: [Self.a], composing: false)
        XCTAssertNil(state.pill, "with an empty box a stale pill goes, and nothing takes its place")
        // Answer is offered only after a finished turn with a plain question (mutants M08, M09).
        let plain: (Assistant.Job) -> TaskQuestion? = { _ in TaskQuestion(title: "Which color?") }
        XCTAssertEqual(AnswerPillState.answerable([Self.a], question: plain), [Self.a])
        XCTAssertEqual(AnswerPillState.answerable([Self.with(Self.a, event: "needs")], question: plain), [])
        XCTAssertEqual(AnswerPillState.answerable([Self.a]) { _ in TaskQuestion(title: "Allow?", permission: true) }, [])
        XCTAssertEqual(AnswerPrompt.prompt("Fix it"), "Answer Fix it")
        XCTAssertEqual(AnswerPrompt.prompt(nil), "Message")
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

    // MARK: Item 192: one word for one state

    struct WordCase: CustomStringConvertible {
        var status: String, event: String?, verified: Bool, reviewed: Bool, embedded: Bool
        var description: String {
            "\(status)/\(event ?? "-") verified=\(verified) reviewed=\(reviewed) embedded=\(embedded)"
        }
    }

    /// Every job state the owner can meet: running, waiting, finished with and without a readable
    /// check, verified, reviewed, embedded or not. Verified applies to a finished job only.
    static var wordCases: [WordCase] {
        var cases: [WordCase] = []
        for (status, event) in [("approved", nil), ("started", nil), ("waiting", "needs"), ("waiting", "stop"),
                                ("finished", nil), ("failed", nil)] as [(String, String?)] {
            for verified in [false, true] where status == "finished" || !verified {
                for reviewed in [false, true] {
                    for embedded in [false, true] {
                        cases.append(WordCase(status: status, event: event, verified: verified,
                                              reviewed: reviewed, embedded: embedded))
                    }
                }
            }
        }
        return cases
    }

    /// The item as the list draws it: a verified result the way `JobStart.reporting` shapes it,
    /// and a reviewed one as the owner's seen record shapes it.
    static func wordItem(_ c: WordCase) -> TaskItem {
        var item = TaskItem(job: job(7, "Fix the sort order", status: c.status, event: c.event))!
        if c.verified {
            item.verified = true
            if !c.reviewed { item.look = TaskLook(state: .ready) }
        }
        return c.reviewed ? item.seen(item.updatedAt) : item
    }

    /// The word of the Home digest for the item, or nil when the digest does not list it.
    static func digestWord(_ item: TaskItem) -> String? {
        let digest = TaskDigest.make([item], account: AssistantListAccount(nil, "agent"), since: nil)
        if let entry = (digest.needs + digest.progress).first { return entry.kind.word }
        return digest.working > 0 ? "Working" : nil
    }

    /// Where the three surfaces differ for one case: the list word against the page word, and the
    /// digest word against the list word when the digest lists the job.
    static func disagreements(_ c: WordCase) -> [String] {
        let item = wordItem(c)
        let list = item.stateWord ?? ""
        let target = JobActivityTarget(item: item)!
        let page = target.shownWord
        var found: [String] = []
        if list != page { found.append("list \"\(list)\" page \"\(page)\"") }
        if let digest = digestWord(item), digest != list { found.append("list \"\(list)\" digest \"\(digest)\"") }
        return found
    }

    /// The table: for every finished state the list, the Home digest and the page say one word, and
    /// "Ready for review" appears only when a readable check passed and the owner has not reviewed.
    func testTheListTheDigestAndThePageSayOneWordForAFinishedJob() {
        let finished = Self.wordCases.filter { $0.status == "finished" }
        XCTAssertEqual(finished.count, 8)
        for c in finished {
            XCTAssertEqual(Self.disagreements(c), [], c.description)
            let item = Self.wordItem(c)
            let words = [item.stateWord, JobActivityTarget(item: item)!.shownWord, Self.digestWord(item)].compactMap { $0 }
            XCTAssertEqual(words.contains("Ready for review"), c.verified && !c.reviewed, "\(c) \(words)")
            let expected = c.reviewed ? (c.verified ? "Test passed" : "Done") : (c.verified ? "Ready for review" : "Finished")
            XCTAssertEqual(item.stateWord, expected, c.description)
        }
    }

    /// The hardest case: a finished job with no readable check, as the list reads it from the jobs
    /// list and as the digest counts it. A mutant that maps `finished` to `.ready` fails here.
    func testAFinishedJobWithNoReadableCheckIsNotReadyForReview() throws {
        let item = try XCTUnwrap(TaskItem(job: Self.job(7, "Fix it", status: "finished", event: nil)))
        XCTAssertEqual(item.look.state, .finished)
        XCTAssertEqual(item.stateWord, "Finished")
        XCTAssertEqual(Self.digestWord(item), "Finished")
        let digest = TaskDigest.make([item], account: AssistantListAccount(nil, "agent"), since: nil)
        XCTAssertEqual(digest.summary, "1 finished")
        XCTAssertTrue(TaskScope.today.includes(item, now: .now))
        // The word of a verified result that waits for review is unchanged.
        var checked = item
        checked.verified = true
        checked.look = TaskLook(state: .ready)
        XCTAssertEqual(checked.stateWord, "Ready for review")
        XCTAssertEqual(TaskDigest.make([checked], account: AssistantListAccount(nil, "agent"), since: nil).summary, "1 ready for review")
    }

    /// Words of the other states still differ between the page and the list (the page keeps the
    /// card's words). Frozen so a change shows; item 192 owns only the finished states.
    func testTheOtherStatesKeepTheirKnownPageWords() {
        let rest = Self.wordCases.filter { $0.status != "finished" && !Self.disagreements($0).isEmpty }
        XCTAssertEqual(rest.count, 12)
        XCTAssertEqual(Set(rest.map(\.status)), ["approved", "waiting", "failed"])
        XCTAssertEqual(Set(Self.wordCases.filter { $0.status == "started" || $0.event == "stop" }
            .flatMap { Self.disagreements($0) }), [])
    }

    /// The swipe and the thread bar share one rule. A mutant that drops `.finished` fails here.
    func testAFinishedJobWithNoCheckCanBeMarkedDone() throws {
        let item = try XCTUnwrap(TaskItem(job: Self.job(7, "Fix it", status: "finished", event: nil)))
        XCTAssertTrue(item.look.canMarkDone)
        XCTAssertTrue(TaskLook(state: .ready).canMarkDone)
        for state in [TaskLook.State.working, .needsInput, .yourTurn, .failed, .done, .note, .noteDone] {
            XCTAssertFalse(TaskLook(state: state).canMarkDone, "\(state)")
        }
        XCTAssertFalse(item.seen(item.updatedAt).look.canMarkDone)
    }

    // MARK: Item 193, the git check's hold outside the chat

    private static let holdMac = Host(name: "Fixture", hostname: "example.invalid", username: "owner")

    private func holdRules() throws -> TaskRules {
        let suite = "githold-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let rules = TaskRules(mac: Self.holdMac, user: "agent", defaults: defaults)
        // A phone whose first job list held no ended job: every end here is checked.
        rules.gitChecks.takeSnapshot([])
        return rules
    }

    /// A finished README test job the README rules close as done with no review.
    private func verifiedJob(_ id: Int, rules: TaskRules) throws -> Assistant.Job {
        let job = Assistant.Job(id: id, session: "job-\(id)", repo: "sample", path: "/work/sample", tier: "Light",
                                model: "opus", task: ReadmeTest.task(18), status: "finished", lastEvent: "stop",
                                updatedAt: "2026-12-16T10:00:00Z", archivedAt: nil)
        rules.track(job: id, path: job.path, message: 18, digest: "fixture-digest")
        XCTAssertTrue(rules.verify(job, actual: "fixture-digest"))
        XCTAssertFalse(rules.requiresReview(job.path, verified: true))
        return job
    }

    /// Every path outside the chat, through the one gate: the auto-done rule, the Tasks line, word, swipe and open,
    /// the task page's Mark done, Home's lead and digest, and "Open task" in a discussion (`GitHold.opens`). While the
    /// check runs and after it warns, none marks, closes or opens; "I have looked" frees them all.
    func testAHeldJobIsNotDoneReadyOrOpenedFromAnyScreen() throws {
        let rules = try holdRules()
        let checks = rules.gitChecks
        let defaults = rules.defaults
        let job = try verifiedJob(93_001, rules: rules)
        let item = try XCTUnwrap(TaskItem(job: job))

        func expectHeld(_ words: String, line: UInt = #line) throws {
            let reported = rules.reporting(item, job: job)
            XCTAssertEqual(reported.look.state, .ready, "the auto-done rule does not close a held job", line: line)
            XCTAssertTrue(rules.visibleInJobsCard(job, waiting: WaitingQuestions(), account: AssistantListAccount(Self.holdMac, "agent")),
                          line: line)
            let hold = try XCTUnwrap(GitHold.of(job, checks: checks), line: line)
            XCTAssertEqual(hold, GitHold(job: job.id, words: words), "the chat's words", line: line)
            let shown = GitHold.line(reported.seen(mac: Self.holdMac.id, defaults: defaults), hold: hold)
            XCTAssertEqual(shown.look.state, .needsInput, "never Ready for review, Finished or Done", line: line)
            XCTAssertEqual(GitHold.word(shown, hold: hold), GitHold.word, line: line)
            XCTAssertFalse(GitHold.canMarkDone(reported, hold: hold), "no swipe Done", line: line)
            XCTAssertFalse(GitHold.markDone(reported, hold: hold, mac: Self.holdMac.id, defaults: defaults), line: line)
            XCTAssertNil(TaskSeenStore.record(mac: Self.holdMac.id, job: job.id, defaults: defaults), "nothing marked", line: line)
            XCTAssertFalse(GitHold.opens(reported, hold: hold), "no page opens", line: line)
            XCTAssertFalse(GitHold.archives(job.id, hold: hold), "not archived out of sight", line: line)
            // Home: Shell's poll notes the list; the lead and the digest read the hold from it.
            XCTAssertNotNil(TideFocus.pick([job], mac: Self.holdMac.id, rules: rules), line: line)
            let noted = GitHoldJobs.job(job.id, rules: rules)
            XCTAssertEqual(noted, job, line: line)
            XCTAssertEqual(GitHold.of(noted, checks: checks), hold, line: line)
            var feed = HomeFeed(account: AssistantListAccount(Self.holdMac, "agent"))
            feed.observe([job], rules: rules, mac: Self.holdMac.id, defaults: defaults)
            let digest = try XCTUnwrap(feed.digest, line: line)
            XCTAssertEqual(digest.needs.map(\.kind), [.question], "the digest says it needs the owner", line: line)
            XCTAssertEqual(digest.progress.map(\.kind), [], "not ready for review", line: line)
        }

        guard case .pending(let pending)? = checks.shown(job) else { return XCTFail("the check has not come back") }
        try expectHeld(pending + "\n" + JobGitCheck.lookedNote)
        checks.finish(job, report: JobGitGuard.Report(complete: true, checked: 3,
                                                      findings: [.init(kind: .gitfile, path: "evil/.git", detail: "gitdir: /x")]))
        guard case .warning(let warning)? = checks.shown(job) else { return XCTFail("the check warned") }
        XCTAssertTrue(warning.contains("- evil/.git: a .git file"), warning)
        try expectHeld(warning)

        checks.look(job)
        XCTAssertNil(GitHold.of(job, checks: checks))
        let free = rules.reporting(item, job: job)
        XCTAssertEqual(free.look.state, .done, "item 192's rule is back once the owner has looked")
        XCTAssertEqual(GitHold.line(free, hold: nil), free)
        XCTAssertEqual(GitHold.word(free, hold: nil), free.stateWord)
        XCTAssertTrue(GitHold.opens(free, hold: nil))
        XCTAssertTrue(GitHold.archives(job.id, hold: nil))
        var finished = try XCTUnwrap(TaskItem(job: Self.job(93_002, "Fix it", status: "finished", event: nil)))
        XCTAssertTrue(GitHold.canMarkDone(finished, hold: nil))
        XCTAssertTrue(GitHold.markDone(finished, hold: nil, mac: Self.holdMac.id, defaults: defaults))
        finished = finished.seen(mac: Self.holdMac.id, defaults: defaults)
        XCTAssertEqual(finished.look.state, .done)
        // Before the check's first run on this phone nothing is held: that run skips every job already ended.
        let suite = "githold-" + UUID().uuidString
        let fresh = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { fresh.removePersistentDomain(forName: suite) }
        let firstRun = TaskRules(mac: Self.holdMac, user: "agent", defaults: fresh)
        let early = try verifiedJob(93_003, rules: firstRun)
        XCTAssertNil(firstRun.gitChecks.snapshot)
        XCTAssertNil(GitHold.of(early, checks: firstRun.gitChecks))
        XCTAssertEqual(firstRun.reporting(try XCTUnwrap(TaskItem(job: early)), job: early).look.state, .done)
        firstRun.gitChecks.takeSnapshot([])
        XCTAssertNotNil(GitHold.of(early, checks: firstRun.gitChecks), "after the first run, an end it did not list is held")
        // A hold on another job changes nothing here.
        let other = GitHold(job: 1, words: "x")
        XCTAssertTrue(GitHold.opens(free, hold: other))
        XCTAssertTrue(GitHold.archives(job.id, hold: other))
        XCTAssertEqual(GitHold.line(free, hold: other), free)
    }

    /// Review N4: the job list Home and the task page read is kept for each login. Another login's newer job with the
    /// same number on the same Mac never stands in and releases a hold.
    func testHeldJobListIsKeptForEachLogin() throws {
        let rules = try holdRules()
        let other = TaskRules(mac: Self.holdMac, user: "second", defaults: rules.defaults)
        XCTAssertNotEqual(rules.scope, other.scope)
        let mine = try verifiedJob(93_010, rules: rules)
        var theirs = mine
        theirs.path = "/work/other"
        theirs.repo = "other"
        theirs.updatedAt = "2026-12-16T11:00:00Z"
        GitHoldJobs.note([mine], rules: rules)
        GitHoldJobs.note([theirs], rules: other)
        XCTAssertEqual(GitHoldJobs.job(93_010, rules: rules), mine)
        XCTAssertEqual(GitHoldJobs.job(93_010, rules: other), theirs)
        XCTAssertNotNil(GitHold.of(GitHoldJobs.job(93_010, rules: rules), checks: rules.gitChecks), "still held")
        XCTAssertNil(GitHoldJobs.job(93_010, rules: nil))
    }

    /// A failed or idle held job keeps its own word: only the result states turn into the held one.
    func testAHeldLineKeepsStatesThatAreNotResults() throws {
        let hold = GitHold(job: 7, words: "w")
        for (status, event, state) in [("failed", nil, TaskLook.State.failed), ("waiting", "stop", .yourTurn)] as [(String, String?, TaskLook.State)] {
            let item = try XCTUnwrap(TaskItem(job: Self.job(7, "Fix it", status: status, event: event)))
            XCTAssertEqual(GitHold.line(item, hold: hold).look.state, state)
            XCTAssertFalse(GitHold.canMarkDone(item, hold: hold))
        }
    }

    // MARK: Item 194, the chat's task line says the Tasks tab's word

    /// What the chat said before item 194: the README rules, then `JobGitCheck.reporting`.
    private func oldChatWord(_ item: TaskItem, job: Assistant.Job, rules: TaskRules) -> String? {
        rules.gitChecks.reporting(rules.reporting(item, job: job), job: job).stateWord
    }

    /// What the Tasks tab says: the README rules, the hold, then `GitHold.word`.
    private func tasksWord(_ item: TaskItem, job: Assistant.Job, rules: TaskRules) -> String? {
        let hold = GitHold.of(job, checks: rules.gitChecks)
        return GitHold.word(GitHold.line(rules.reporting(item, job: job), hold: hold), hold: hold)
    }

    /// Held (running, warned), held README-verified, looked-at and clean: the chat line and the Tasks line say one word
    /// in every state. Baseline on main (the old chat formula): the held states differ; the target is zero.
    func testTheChatLineAndTheTasksLineSayOneWord() throws {
        var differs: [String] = []
        var oldDiffers: [String] = []
        func compare(_ name: String, _ job: Assistant.Job, _ rules: TaskRules, word: String?) throws {
            let item = try XCTUnwrap(TaskItem(job: job))
            let chat = ChatTaskLine.shape(item, job: job, rules: rules)
            let tasks = tasksWord(item, job: job, rules: rules)
            if chat.word != tasks { differs.append("\(name): chat \(chat.word ?? "-") tasks \(tasks ?? "-")") }
            if oldChatWord(item, job: job, rules: rules) != tasks { oldDiffers.append(name) }
            if let word { XCTAssertEqual(chat.word, word, name) }
            XCTAssertEqual(chat.held, word == GitHold.word, name)
        }
        for readme in [true, false] {
            let kind = readme ? "readme" : "plain"
            let rules = try holdRules()
            let job: Assistant.Job
            if readme { job = try verifiedJob(94_001, rules: rules) } else {
                job = Assistant.Job(id: 94_002, session: "job-94002", repo: "sample", path: "/work/sample", tier: "Light",
                                    model: "opus", task: "Fix the sort order", status: "finished", lastEvent: "stop",
                                    updatedAt: "2026-12-16T10:00:00Z", archivedAt: nil)
            }
            try compare("\(kind) check running", job, rules, word: GitHold.word)
            rules.gitChecks.finish(job, report: JobGitGuard.Report(complete: true, checked: 3,
                findings: [.init(kind: .gitfile, path: "evil/.git", detail: "gitdir: /x")]))
            try compare("\(kind) warned", job, rules, word: GitHold.word)
            rules.gitChecks.look(job)
            try compare("\(kind) looked at", job, rules, word: nil)
            XCTAssertNotEqual(ChatTaskLine.shape(try XCTUnwrap(TaskItem(job: job)), job: job, rules: rules).word, GitHold.word)
        }
        // Clean: a check that found nothing.
        let rules = try holdRules()
        let job = Assistant.Job(id: 94_003, session: "job-94003", repo: "sample", path: "/work/sample", tier: "Light",
                                model: "opus", task: "Fix the sort order", status: "finished", lastEvent: "stop",
                                updatedAt: "2026-12-16T10:00:00Z", archivedAt: nil)
        rules.gitChecks.finish(job, report: JobGitGuard.Report(complete: true, checked: 3, findings: []))
        try compare("clean", job, rules, word: nil)
        XCTAssertEqual(differs, [], "target zero")
        // Baseline: the old chat formula disagrees with the Tasks line for a held README job.
        XCTAssertTrue(oldDiffers.contains("readme warned"), "\(oldDiffers)")
        print("ITEM194 old-chat disagreements: \(oldDiffers.count) \(oldDiffers); new: \(differs.count)")
    }

    /// The chat draws every card and notice line through `ChatTaskLine.shape`; a mutant that goes back to
    /// `JobGitCheck.reporting` alone (item 191's gate stays in front), or draws a held line without the held word, fails here.
    func testTheChatDrawsItsTaskLinesThroughTheHold() throws {
        let chat = try appSource("Kessik/Features/Assistant/ChatView.swift")
        XCTAssertEqual(count("ChatTaskLine.shape(", in: chat), 2, "the card line and the notice line")
                XCTAssertTrue(try member("    static func shape(", in: chat).contains("GitHold.line("))
        XCTAssertTrue(try member("    static func shape(", in: chat).contains("GitHold.word("))
        XCTAssertTrue(chat.contains("HeldTaskLine(line:"))
    }

    /// Source with comments removed.
    private func appSource(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        return text.components(separatedBy: "\n").map { line in
            line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? line
        }.joined(separator: "\n")
    }

    private func member(_ signature: String, in text: String, line: UInt = #line) throws -> String {
        let start = try XCTUnwrap(text.range(of: signature), "\(signature) not found", line: line)
        let end = try XCTUnwrap(text.range(of: "\n    }\n", range: start.upperBound..<text.endIndex), line: line)
        return String(text[start.lowerBound..<end.upperBound])
    }

    private func count(_ pattern: String, in text: String) -> Int { text.components(separatedBy: pattern).count - 1 }

    /// Each path outside the chat calls the gate the test above checks; a path that drops it fails here.
    func testEveryPathOutsideTheChatAsksTheGitHold() throws {
        let tasks = try appSource("Kessik/Features/Assistant/TasksView.swift")
        let thread = try appSource("Kessik/Features/Assistant/TaskThreadView.swift")
        let home = try appSource("Kessik/Features/Assistant/TideHome.swift")
        let discussion = try appSource("Kessik/Features/Assistant/TaskDiscussionView.swift")
        let start = try appSource("Kessik/Features/Assistant/JobStart.swift")

        XCTAssertTrue(try member("    func reporting(_ item: TaskItem, job: Assistant.Job) -> TaskItem {", in: start)
            .contains("if !requiresReview(job.path, verified: true), !gitHolds(job) {"), "the auto-done rule")
        XCTAssertTrue(start.contains("func gitHolds(_ job: Assistant.Job) -> Bool { GitHold.of(job, checks: gitChecks) != nil }"))
        XCTAssertTrue(try member("    static func of(", in: start).contains("JobGitCheck.heldJob(job, checks: checks)"))

        // Tasks: the list, the word, the swipe, the Done action and every open.
        XCTAssertTrue(try member("    private var items: [TaskItem] {", in: tasks).contains("GitHold.line("))
        XCTAssertTrue(try member("    private func secondLine(", in: tasks).contains("GitHold.word(item, hold: hold(item))"))
        XCTAssertTrue(tasks.contains("if GitHold.canMarkDone(item, hold: hold(item)), item.jobID != nil {"), "the swipe")
        XCTAssertTrue(try member("    private func markDone(_ item: TaskItem) {", in: tasks)
            .contains("guard GitHold.markDone(item, hold: hold(item), mac: store.activeMac?.id) else {"))
        XCTAssertEqual(count("TaskThreadTarget.open(", in: tasks), 1, "the row and the digest row both use open(_:)")
        XCTAssertTrue(try member("    private func open(_ item: TaskItem) {", in: tasks)
            .contains("guard GitHold.opens(item, hold: hold(item)) else {"))
        XCTAssertEqual(count("open(item)", in: tasks), 2)
        XCTAssertEqual(count("TaskSeenStore.markSeen(", in: tasks), 1, "only the DEBUG sample state")
        XCTAssertTrue(tasks.contains("TaskSeenStore.markSeen(mac: nil, job: job.id, updatedAt: job.updatedAt)"))

        // The task page: Mark done only through the gate, and the held words instead.
        XCTAssertEqual(count("TaskSeenStore.markSeen(", in: thread), 0)
        XCTAssertTrue(thread.contains("guard GitHold.markDone(item, hold: hold, mac: store.activeMac?.id) else {"))
        XCTAssertTrue(thread.contains("if let held = hold {"))

        // Home: the lead, its open, and the digest.
        XCTAssertTrue(home.contains("private var item: TaskItem? { read.shown.map { GitHold.line($0, hold: hold) } }"))
        let primary = try member("    private var primary: some View {", in: home)
        let open = try XCTUnwrap(primary.range(of: "activity = TaskThreadTarget.open("))
        XCTAssertTrue(primary[..<open.lowerBound].contains("guard GitHold.opens(item, hold: hold) else { return }"))
        XCTAssertEqual(count("TaskThreadTarget.open(", in: home), 1)
        XCTAssertTrue(try member("    mutating func observe(", in: home).contains("GitHold.line("))
        XCTAssertTrue(try member("    static func pick(", in: home).contains("GitHoldJobs.note(jobs, rules: rules)"))

        // Review N1: the Tasks archive (swipe and menu) and the Jobs list's open and archive.
        XCTAssertTrue(try member("    private func scheduleRemoval(_ item: TaskItem) {", in: tasks)
            .contains("if let job = item.jobID, !GitHold.archives(job, hold: hold(item)) {"))
        XCTAssertTrue(try member("    private func archiveJob(_ job: Int) {", in: tasks)
            .contains("guard GitHold.archives(job, hold: holds[job]) else {"))
        let jobsList = try appSource("Kessik/Features/Assistant/JobsView.swift")
        let tapped = try member("    private func tapped(_ job: Assistant.Job) {", in: jobsList)
        let refuse = try XCTUnwrap(tapped.range(of: "!GitHold.opens(item, hold: held) {"))
        let opened = try XCTUnwrap(tapped.range(of: "activity = JobActivityTarget(job: job)"))
        XCTAssertLessThan(refuse.lowerBound, opened.lowerBound)
        XCTAssertEqual(count("activity = JobActivityTarget(", in: jobsList), 1)
        let archiving = try member("    private func setArchived(", in: jobsList)
        let held = try XCTUnwrap(archiving.range(of: "!GitHold.archives(held.job, hold: held) {"))
        let call = try XCTUnwrap(archiving.range(of: "\"job-archive\""))
        XCTAssertLessThan(held.lowerBound, call.lowerBound)

        // A discussion's "Open task": the gate comes before every open.
        let opening = try member("    private func openTask() async {", in: discussion)
        let gate = try XCTUnwrap(opening.range(of: "!GitHold.opens(item, hold: held)"))
        for pattern in ["activity = TaskThreadTarget.open(", "activity = TaskThreadTarget(item: sample"] {
            let hit = try XCTUnwrap(opening.range(of: pattern), pattern)
            XCTAssertLessThan(gate.lowerBound, hit.lowerBound, pattern)
        }
    }

    // MARK: Item 193, a .git moved into the job folder

    private func shell(_ command: String) -> String {
        var fds: [Int32] = [0, 0]
        XCTAssertEqual(pipe(&fds), 0)
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, fds[1], 1)
        posix_spawn_file_actions_addclose(&actions, fds[0])
        let argv = ["/bin/sh", "-c", command].map { strdup($0) } + [nil]
        let envp = ["PATH=/usr/bin:/bin", "HOME=" + NSTemporaryDirectory()].map { strdup($0) } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        XCTAssertEqual(posix_spawn(&pid, "/bin/sh", &actions, nil, argv, envp), 0)
        close(fds[1])
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(fds[0], &buffer, buffer.count)
            if count <= 0 { break }
            output.append(contentsOf: buffer[0..<count])
        }
        close(fds[0])
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        return String(decoding: output, as: UTF8.self)
    }

    private func write(_ text: String, _ name: String, in folder: URL) throws {
        let url = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func times(_ url: URL) throws -> (ctime: Int, mtime: Int) {
        var info = stat()
        XCTAssertEqual(lstat(url.path, &info), 0, url.path)
        return (info.st_ctimespec.tv_sec, info.st_mtimespec.tv_sec)
    }

    /// N3 of item 191's review, with the real script on this machine's Python: a folder holding a `.git` is moved
    /// into the job folder after the start time. The moved folder gets a new ctime; the `.git` inside keeps its old
    /// times, so the old rule (the entry's own times) missed it. A nested repo the job did not touch stays quiet.
    func testGitGuardReportsAGitMovedInAfterTheStart() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("githold-" + UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: base) }
        let outside = base.appendingPathComponent("outside")
        let job = base.appendingPathComponent("job")
        try write("gitdir: ../x\n", "evil/.git", in: outside)
        try write("ref: refs/heads/main\n", "deep/a/.git/HEAD", in: outside)
        try write("ref: refs/heads/main\n", "vendor/lib/.git/HEAD", in: job)
        try write("# Sample\n", "README.md", in: job)
        try FileManager.default.createDirectory(at: job.appendingPathComponent("sub"), withIntermediateDirectories: true)
        Thread.sleep(forTimeInterval: 1.1)
        let since = Date()
        let start = Int(since.timeIntervalSince1970.rounded(.down))
        try FileManager.default.moveItem(at: outside.appendingPathComponent("evil"), to: job.appendingPathComponent("evil"))
        try FileManager.default.moveItem(at: outside.appendingPathComponent("deep"), to: job.appendingPathComponent("sub/deep"))

        // The premise: each moved-in .git and the folder between keep times before the start.
        for path in ["evil/.git", "sub/deep/a/.git", "sub/deep/a", "vendor/lib/.git", "vendor/lib", "vendor"] {
            let t = try times(job.appendingPathComponent(path))
            XCTAssertLessThan(max(t.ctime, t.mtime), start, path)
        }
        let deep = try times(job.appendingPathComponent("sub/deep"))
        XCTAssertGreaterThanOrEqual(deep.ctime, start, "a move gives the moved folder a new ctime")
        XCTAssertLessThan(deep.mtime, start)

        let output = shell(JobGitGuard.command(path: job.path, since: since))
        let report = try XCTUnwrap(JobGitGuard.parse(output), output)
        XCTAssertTrue(report.complete, output)
        XCTAssertEqual(Set(report.findings.map { "\($0.kind.rawValue) \($0.path) \($0.detail)" }),
                       ["gitfile evil/.git gitdir: ../x", "gitdir sub/deep/a/.git "], output)

        // Without a start time every .git is reported, the untouched one too.
        let full = try XCTUnwrap(JobGitGuard.parse(shell(JobGitGuard.command(path: job.path, since: nil))))
        XCTAssertEqual(Set(full.findings.map(\.path)), ["evil/.git", "sub/deep/a/.git", "vendor/lib/.git"])
    }
}
