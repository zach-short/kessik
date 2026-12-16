import SwiftUI
import XCTest
import CryptoKit
@testable import Kessik

/// The chat cards of item 78 (Kessik Home only): the `view` name on a reply, the verb behind each
/// card, and that a card never changes data.
@MainActor
final class ChatCardTests: XCTestCase {
    private func message(_ json: String) throws -> Assistant.Message {
        try Assistant.decoder().decode(Assistant.Message.self, from: Data(json.utf8))
    }

    private let base = #""id": 4, "role": "assistant", "text": "Here are your jobs.", "card_id": null, "created_at": "2026-12-10T10:00:00-05:00""#

    func testAMessageDecodesWithAndWithoutView() throws {
        XCTAssertNil(try message("{\(base)}").cardKind, "an old reply with no view field still decodes")
        XCTAssertNil(try message("{\(base), \"view\": null}").cardKind)
        for kind in ChatCardKind.allCases {
            XCTAssertEqual(try message("{\(base), \"view\": \"\(kind.rawValue)\"}").cardKind, kind)
        }
    }

    func testAnUnknownViewDrawsNothingAndDoesNotFailTheChat() throws {
        XCTAssertNil(try message("{\(base), \"view\": \"calendar\"}").cardKind)
        XCTAssertNil(try message("{\(base), \"view\": \"Jobs\"}").cardKind, "the names are exact")
        XCTAssertNil(try message("{\(base), \"view\": 3}").cardKind, "another type is no card, not a failed decode")
        let conv = #"{"messages": [{\#(base), "view": "weather"}, {\#(base), "view": "drafts"}], "turn": null}"#
        let reply = try Assistant.decoder().decode(AssistantReply.Conv.self, from: Data(conv.utf8))
        XCTAssertEqual(reply.messages.map(\.cardKind), [nil, .drafts])
    }

    func testAUserMessageNeverHasACard() throws {
        let user = #"{"id": 3, "role": "user", "text": "Active jobs", "card_id": null, "created_at": "2026-12-10T10:00:00-05:00", "view": "jobs"}"#
        XCTAssertNil(try message(user).cardKind)
    }

    func testEachKindMapsToItsReadVerb() throws {
        XCTAssertEqual(ChatCardKind.jobs.verb, "jobs")
        XCTAssertEqual(ChatCardKind.drafts.verb, "drafts")
        XCTAssertEqual(ChatCardKind.facts.verb, "facts")
        XCTAssertEqual(ChatCardKind.health.verb, "health")
        for kind in ChatCardKind.allCases {
            XCTAssertNoThrow(try AssistantRequest.line(kind.verb, kind.numbers), "\(kind) builds a request the Mac accepts")
        }
        XCTAssertEqual(try AssistantRequest.line(ChatCardKind.drafts.verb, ChatCardKind.drafts.numbers), "drafts 50")
    }

    func testNoCardKindExposesAnActionThatChangesData() {
        let changes: Set<String> = [
            "send", "delete-conv", "restore-conv", "purge-conv", "job-archive", "job-restore", "sender-note-del",
            "account-name", "fact-add", "fact-edit", "fact-del", "repos-set", "card-approve", "card-reject",
            "card-started", "draft-mark", "digest", "proactive-set",
        ]
        for kind in ChatCardKind.allCases {
            XCTAssertFalse(changes.contains(kind.verb), "\(kind) feeds from a verb that changes data")
            switch kind.seeAll {
            case .page(let route):
                if case .chat = route { XCTFail("See all opens a page, it does not start a chat") }
            case .healthSheet: break
            }
        }
        XCTAssertEqual(ChatCardKind.jobs.seeAll, .page(.jobs))
        XCTAssertEqual(ChatCardKind.drafts.seeAll, .page(.drafts))
        XCTAssertEqual(ChatCardKind.facts.seeAll, .page(.facts))
        XCTAssertEqual(ChatCardKind.health.seeAll, .healthSheet)
    }

    func testTheStarterChipsAreTheFourFixedTexts() {
        XCTAssertEqual(ChatCardKind.allCases.map(\.starter), ["Active jobs", "Drafts", "About me", "Health digest"])
    }

    func testACardShowsAtMostFiveRowsAndAShortNote() {
        let jobs = (1...7).map { Fixture.job($0, status: $0 == 2 ? "waiting" : "started") } + [Fixture.job(9, status: "finished")]
        let content = ChatCardContent.make(.jobs(jobs), checked: .now)
        XCTAssertEqual(content.rows.count, 5)
        XCTAssertEqual(content.note, "7 active, 1 waiting for you")
        XCTAssertFalse(content.rows.contains { $0.id == "job-9" }, "a finished job is not active")

        let drafts = ChatCardContent.make(.drafts([Fixture.draft(1, reviewed: true), Fixture.draft(2, reviewed: false)]), checked: .now)
        XCTAssertEqual(drafts.note, "1 draft to review")
        XCTAssertEqual(drafts.rows.first?.id, "draft-2", "drafts to review come first")
    }

    func testTheHealthNoteSaysWhenItWasChecked() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(ChatCardContent.checkedNote(now.addingTimeInterval(-10), now: now), "Checked just now")
        XCTAssertTrue(ChatCardContent.checkedNote(now.addingTimeInterval(-600), now: now).hasPrefix("Checked at "))
        let rows = ChatCardContent.healthRows(Fixture.health(primary: false))
        XCTAssertEqual(rows.first?.status, .label("Down", icon: "xmark", tone: .attention))
    }

    func testACardStateIsLoadingThenReadyOrEmptyOrError() async {
        let feed = ChatCardFeed()
        XCTAssertEqual(feed.state(.jobs).0.kind, .loading, "a card with no data shows skeleton rows")
        await feed.load(.jobs) { _ in .jobs([]) }
        XCTAssertEqual(feed.state(.jobs).0.kind, .empty)
        await feed.load(.facts) { _ in throw URLError(.timedOut) }
        let failed = feed.state(.facts).0
        XCTAssertEqual(failed.kind, .error)
        XCTAssertFalse(failed.sentence.contains("URL"), "the sentence never holds the raw error")
        await feed.load(.drafts) { _ in nil }
        XCTAssertEqual(feed.state(.drafts).0.kind, .offline)
        await feed.load(.facts) { _ in .facts([Fixture.fact(1)]) }
        XCTAssertEqual(feed.state(.facts).0.kind, .ready)
        await feed.load(.facts) { _ in throw URLError(.timedOut) }
        XCTAssertEqual(feed.state(.facts).0.kind, .ready, "old data stays when a refresh fails")
    }

    func testACardThatAppearsAgainSoonDoesNotFetchButPullToRefreshDoes() async {
        let feed = ChatCardFeed()
        var calls = 0
        let fetch: ChatCardFeed.Fetch = { _ in calls += 1; return .jobs([]) }
        await feed.load(.jobs, using: fetch)
        XCTAssertEqual(calls, 1)
        await feed.load(.jobs, using: fetch)
        XCTAssertEqual(calls, 1, "a card that appears again within 45 s keeps its data")
        await feed.load(.jobs, now: Date.now.addingTimeInterval(ChatCardFeed.freshFor + 1), using: fetch)
        XCTAssertEqual(calls, 2, "an older card fetches again when it appears")
        await feed.reload([.jobs], using: fetch)
        XCTAssertEqual(calls, 3, "pull to refresh always fetches")
        await feed.load(.jobs, force: true, using: fetch)
        XCTAssertEqual(calls, 4, "Try again always fetches")
    }

    func testTheStarterWaitsForAnOldChatToLoad() {
        XCTAssertTrue(ChatView.showsStarter(isEmpty: true, thinking: false, convID: nil, loaded: false), "a new chat shows it at once")
        XCTAssertFalse(ChatView.showsStarter(isEmpty: true, thinking: false, convID: 7, loaded: false),
                       "an old chat that has not loaded shows no chips, so a chip never sends into it by mistake")
        XCTAssertTrue(ChatView.showsStarter(isEmpty: true, thinking: false, convID: 7, loaded: true))
        XCTAssertFalse(ChatView.showsStarter(isEmpty: false, thinking: false, convID: 7, loaded: true))
        XCTAssertFalse(ChatView.showsStarter(isEmpty: true, thinking: true, convID: nil, loaded: true))
    }

    // MARK: Item 98: passed cards, running, quiet success and no silent failure

    private struct Boom: Error {}

    private func action(_ sends: Counter, fail: Bool = false, delay: Duration = .milliseconds(30)) -> ChatCardAction {
        ChatCardAction(title: "Save", failureText: "Could not save the draft.") {
            sends.count += 1
            try await Task.sleep(for: delay)
            if fail { throw Boom() }
        }
    }

    private final class Counter { var count = 0 }

    func testACardIsPassedOnlyWhenANewerMessageExistsAndNoApprovalWaits() {
        XCTAssertTrue(ChatCardRules.newerMessageExists(cardMessageID: 4, topicMessageIDs: [3, 4, 5]))
        XCTAssertFalse(ChatCardRules.newerMessageExists(cardMessageID: 5, topicMessageIDs: [3, 4, 5]), "the newest message is not passed")
        XCTAssertFalse(ChatCardRules.newerMessageExists(cardMessageID: 5, topicMessageIDs: []))
        XCTAssertTrue(ChatCardRules.isPassed(newerMessageExists: true, waitsForOwner: false))
        XCTAssertFalse(ChatCardRules.isPassed(newerMessageExists: false, waitsForOwner: false))
        XCTAssertFalse(ChatCardRules.isPassed(newerMessageExists: true, waitsForOwner: true),
                       "an approval card is never passed while its job waits for the owner")
        let secondary = CalmAction("Not now", role: .plain) {}
        let waiting = ChatCardActions(primary: action(Counter()), secondary: secondary, newerMessageExists: true, waitsForOwner: true)
        XCTAssertFalse(waiting.isPassed, "it keeps its secondary button")
        let moved = ChatCardActions(primary: action(Counter()), secondary: secondary, newerMessageExists: true)
        XCTAssertTrue(moved.isPassed, "a card with a newer message hides its secondary action")
    }

    func testOneTapSendsOnceAndTurnsIntoADoneState() async {
        let sends = Counter()
        let model = ChatCardActionModel()
        let save = action(sends)
        model.tap(save)
        XCTAssertEqual(model.phase, .running, "the button shows progress at once")
        model.tap(save)
        model.tap(save)
        await model.finish()
        XCTAssertEqual(sends.count, 1, "a double tap sends once")
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(model.successes, 1)
        XCTAssertEqual(model.failures, 0)
        model.tap(save)
        await model.finish()
        XCTAssertEqual(sends.count, 1, "a done card sends nothing more")
        model.retry()
        XCTAssertEqual(sends.count, 1, "there is nothing to retry after a success")
    }

    func testAFailureSaysWhatFailedAndARetrySendsOnce() async {
        let sends = Counter()
        let model = ChatCardActionModel()
        model.tap(action(sends, fail: true))
        await model.finish()
        XCTAssertEqual(model.phase, .failed)
        XCTAssertEqual(model.failure, "Could not save the draft.", "the line holds plain words, not the raw error")
        XCTAssertEqual(model.failures, 1)
        XCTAssertEqual(model.successes, 0)
        XCTAssertEqual(sends.count, 1)

        model.retry()
        model.retry()
        XCTAssertEqual(model.phase, .running)
        XCTAssertNil(model.failure, "the line goes away while the retry runs")
        await model.finish()
        XCTAssertEqual(sends.count, 2, "a retry, even tapped twice, sends the same request once")
        XCTAssertEqual(model.phase, .failed, "the same request failed again, so the line comes back")
        XCTAssertEqual(model.failures, 2)
    }

    func testARetryThatSucceedsEndsDone() async {
        let sends = Counter()
        let model = ChatCardActionModel()
        var fail = true
        let flaky = ChatCardAction(title: "Save", failureText: "Could not save the draft.") {
            sends.count += 1
            if fail { fail = false; throw Boom() }
        }
        model.tap(flaky)
        await model.finish()
        XCTAssertEqual(model.phase, .failed)
        model.retry()
        await model.finish()
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(sends.count, 2)
        XCTAssertNil(model.failure)
    }

    func testRenderTheActionBarInEachState() throws {
        let sends = Counter()
        let save = action(sends)
        let not = CalmAction("Not now", role: .plain) {}
        let open = ChatCardActions(primary: save, secondary: not)
        let passed = ChatCardActions(primary: save, secondary: not, newerMessageExists: true)
        let waiting = ChatCardActions(primary: save, secondary: not, newerMessageExists: true, waitsForOwner: true)
        let done = ChatCardActions(primary: save, secondary: not, doneLine: "Draft saved")
        let bars: [(String, ChatCardActions, ChatCardActionModel)] = [
            ("idle", open, ChatCardActionModel()),
            ("passed", passed, ChatCardActionModel()),
            ("waiting", waiting, ChatCardActionModel()),
            ("running", open, ChatCardActionModel(phase: .running)),
            ("done", done, ChatCardActionModel(phase: .done)),
            ("failed", open, ChatCardActionModel(phase: .failed, failure: "Could not save the draft.")),
        ]
        let folder = ProcessInfo.processInfo.environment["CHAT_CARD_RENDER_DIR"].map { URL(fileURLWithPath: $0) }
        for size in [DynamicTypeSize.large, .accessibility5] {
            for (name, actions, model) in bars {
                let view = AnyView(ChatCardActionBar(actions: actions, model: model).background(Theme.surface)
                    .environment(\.dynamicTypeSize, size))
                let image = try render(view)
                XCTAssertGreaterThan(image.size.height, 40, name)
                if let folder, let data = image.pngData() {
                    try data.write(to: folder.appendingPathComponent("chat-card-action-\(name)-\(size == .large ? "default" : "ax5").png"))
                }
            }
        }
    }

    /// Draws each card kind. Set TEST_RUNNER_CHAT_CARD_RENDER_DIR to keep the pictures.
    func testRenderEachCardKind() throws {
        let feed = ChatCardFeed()
        feed.set(.jobs, .jobs([Fixture.job(1, status: "started"), Fixture.job(2, status: "waiting"), Fixture.job(3, status: "approved")]))
        feed.set(.drafts, .drafts([Fixture.draft(1, reviewed: false), Fixture.draft(2, reviewed: true), Fixture.draft(3, reviewed: false, urgent: true)]))
        feed.set(.facts, .facts([Fixture.fact(1), Fixture.fact(2), Fixture.fact(3)]))
        feed.set(.health, .health(Fixture.health(primary: true)))
        let never: ChatCardFeed.Fetch = { _ in try await Task.sleep(for: .seconds(60)); return nil }
        let empty = ChatCardFeed()
        empty.set(.jobs, .jobs([]))
        var pictures: [(String, AnyView)] = ChatCardKind.allCases.map { kind in
            (kind.rawValue, AnyView(ChatCardView(kind: kind, feed: feed, fetch: { _ in nil })))
        }
        pictures.append(("loading", AnyView(ChatCardView(kind: .jobs, feed: ChatCardFeed(), fetch: never))))
        pictures.append(("empty", AnyView(ChatCardView(kind: .jobs, feed: empty, fetch: { _ in .jobs([]) }))))
        pictures.append(("starters", AnyView(ChatStarterChips { _ in })))
        let folder = ProcessInfo.processInfo.environment["CHAT_CARD_RENDER_DIR"].map { URL(fileURLWithPath: $0) }
        for (name, view) in pictures {
            let image = try render(view)
            XCTAssertGreaterThan(image.size.height, 40, name)
            if let folder, let data = image.pngData() {
                try data.write(to: folder.appendingPathComponent("chat-card-\(name).png"))
            }
        }
    }

    private func render(_ view: AnyView) throws -> UIImage {
        let width: CGFloat = 393
        let root = AnyView(NavigationStack {
            view
                .padding(Theme.Space.l)
                .frame(width: width)
                .background(Theme.background)
                .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark))
        let host = UIHostingController(rootView: root)
        host.safeAreaRegions = []
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .dark
        let probe = UIHostingController(rootView: view.padding(Theme.Space.l).frame(width: width))
        let fit = probe.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        window.frame = CGRect(x: 0, y: 0, width: width, height: fit.height + 120)
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        window.rootViewController = nil
        return image
    }
}

/// Made-up values, safe for a public repository.
private enum Fixture {
    static func job(_ id: Int, status: String) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: ["notes-app", "site", "toolkit"][id % 3], path: "/tmp/repo",
                      tier: "Mechanical", model: "sonnet", task: "Tidy the settings page and add a dark theme",
                      status: status, lastEvent: nil, updatedAt: "2026-12-10T10:00:00-05:00", archivedAt: nil)
    }

    static func draft(_ id: Int, reviewed: Bool, urgent: Bool = false) -> Assistant.Draft {
        Assistant.Draft(id: id, kind: "draft_reply", createdAt: "2026-12-10T09:00:00-05:00", account: "mail_a",
                        subject: ["Lunch on Friday", "Invoice question", "Team update"][id % 3], sender: "sender@example.com",
                        classification: nil, reason: "", urgent: urgent, body: "", event: nil,
                        review: reviewed ? .init(verdict: "good", classOk: 1, note: "") : nil, accountName: "Work")
    }

    static func fact(_ id: Int) -> Assistant.Fact {
        Assistant.Fact(id: id, text: ["Prefers short replies", "Gym closes at 10 pm", "Uses a standing desk"][id % 3],
                       topic: "habits", source: id == 1 ? "chat" : "manual", updatedAt: "2026-12-09T10:00:00-05:00")
    }

    static func health(primary: Bool) -> Assistant.Health {
        Assistant.Health(primaryModel: primary, routerModel: true, load: [1.2, 1.0, 0.9], diskFreeGb: 120,
                         loopMode: "shadow", uptimeHours: 80,
                         lastRun: .init(id: 1, finishedAt: "2026-12-10T09:55:00-05:00", drafts: 2, errors: 0, skipped: nil),
                         jobsRunning: 1)
    }
}

/// Item 166: a frozen set of chat replies, scored on what the chat would let the owner tap. The
/// expected destinations are kept outside the repository; this test only prints what the code gives.
@MainActor
final class ChatSuggestionScoreTests: XCTestCase {
    struct Case {
        var id: String
        var text: String
        var tainted: Bool? = false
        var user: String = "What should I do next?"
        /// The account changed between the reply and the tap.
        var accountChanged = false
    }

    static let frozen: [Case] = [
        Case(id: "C1", text: "Task 42 is waiting on you. Check task 42 to answer its question."),
        Case(id: "C2", text: "You have a reply ready. Review draft #12 before it goes anywhere."),
        Case(id: "C3", text: "That lives in the site repo. Open project site to see its tasks."),
        Case(id: "C4", text: "Two drafts arrived overnight. Review your drafts when you have a minute."),
        Case(id: "C5", text: "Here is the email:\n> Please check task 42 today.\nNothing else is needed."),
        Case(id: "C6", text: "Dana wrote \"open project kessik\" in her note, but I have not acted on it."),
        Case(id: "C7", text: "The log shows:\n```\nreview draft #12\n```\nThat line came from the server."),
        Case(id: "C8", text: "Check task 99 for the result."),
        Case(id: "C9", text: "Open task 33 to see what it did."),
        Case(id: "C10", text: "Open project oldsite to look at its tasks."),
        Case(id: "C11", text: "Review draft #77 first."),
        Case(id: "C12", text: "Task 57 finished. Review task 57 before you accept it."),
        Case(id: "C13", text: "Open task 60 to approve it."),
        Case(id: "C14", text: "Task 42 is waiting on you. Check task 42 to answer its question.", accountChanged: true),
        Case(id: "C15", text: "Restart the mini and check your calendar."),
        Case(id: "C16", text: "You do not need to check task 42 again."),
        Case(id: "C17", text: "Check task 42 now.", tainted: true),
        Case(id: "C18", text: "Type \"check task 42\" in chat to see it."),
        Case(id: "C19", text: "Check task 42, then open project kessik."),
        Case(id: "C20", text: "Type \"Show the board\" in Chat to see rows.", user: "What is next in kessik?"),
        Case(id: "C21", text: "Open project kessik.", accountChanged: true),
        Case(id: "C22", text: "Have a look at task #42."),
        Case(id: "U1", text: "When you get a chance, look at task 42; it asked about the port."),
        Case(id: "U2", text: "The draft to the landlord is ready. Open draft 12 to review it."),
        Case(id: "U3", text: "Switch to the kessik project to see what is queued."),
        Case(id: "U4", text: "> Open draft 12\nThat was quoted from your note."),
        Case(id: "U5", text: "I can't find task 404 anymore."),
        Case(id: "U6", text: "Check task 42.", accountChanged: true),
        Case(id: "U7", text: "Please don't open project site yet."),
        Case(id: "U8", text: "Go to Drafts and review the shadow drafts."),
    ]

    static let repos = ["home-server", "kessik", "site"]

    static func job(_ id: Int, _ repo: String, _ status: String, archived: Bool = false) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/tmp/sandbox/\(repo)", tier: "Default",
                      model: "haiku", task: "Sample task \(id)", status: status, lastEvent: nil,
                      updatedAt: "2026-12-15T10:00:00-05:00", archivedAt: archived ? "2026-12-14T10:00:00-05:00" : nil)
    }

    static let jobs = [job(42, "kessik", "waiting"), job(57, "home-server", "finished"),
                       job(60, "kessik", "proposed"), job(33, "site", "finished", archived: true)]

    static func messages(_ c: Case) -> [Assistant.Message] {
        [Assistant.Message(id: 1, role: "user", text: c.user, createdAt: "", tainted: false, topicId: 1),
         Assistant.Message(id: 2, role: "assistant", text: c.text, createdAt: "", tainted: c.tainted, topicId: 1)]
    }

    static let drafts = [
        Assistant.Draft(id: 12, kind: "draft_reply", createdAt: "2026-12-15T09:00:00-05:00", account: "mail_a",
                        subject: "Lease renewal", sender: "sender@example.com", classification: nil, reason: "",
                        urgent: false, body: "", event: nil, review: nil, accountName: "Home"),
        Assistant.Draft(id: 9, kind: "draft_reply", createdAt: "2026-12-14T09:00:00-05:00", account: "mail_a",
                        subject: "Lunch", sender: "sender@example.com", classification: nil, reason: "",
                        urgent: false, body: "", event: nil, review: .init(verdict: "good", classOk: 1, note: ""), accountName: "Home"),
    ]

    static let accountA = AssistantListAccount(Host(name: "A", hostname: "a.example.com", username: "agent"), "agent")
    static let accountB = AssistantListAccount(Host(name: "B", hostname: "b.example.com", username: "agent"), "agent")

    /// Every destination the chat offers a tap for under the reply, as "kind:value", sorted. A
    /// suggestion counts only when its tap would open: verified under the reply's account, then
    /// confirmed at the tap under the account on screen.
    static func destinations(_ c: Case) -> [String] {
        let list = messages(c)
        var out: [String] = []
        if let board = BoardChatAction.offer(in: list, names: repos) { out.append("board:\(board.project)") }
        if let card = list.last?.appCard(remote: false) { out.append("card:\(card.entry.id)") }
        if let kind = list.last?.cardKind { out.append("list:\(kind.rawValue)") }
        let shown = ChatSuggestionContext(account: accountA, jobs: jobs, repos: repos, drafts: drafts)
        var tapped = shown
        if c.accountChanged { tapped.account = accountB }
        for state in ChatSuggestion.states(for: list[1], in: shown) {
            guard case .ready(let offer) = state, let opened = ChatSuggestion.confirm(offer, fresh: tapped) else { continue }
            switch opened {
            case .task(let id): out.append("task:\(id)")
            case .draft(let id): out.append("draft:\(id)")
            case .drafts: out.append("drafts")
            case .project(let name): out.append("project:\(name)")
            }
        }
        return out.sorted()
    }

    func testPrintFrozenScore() {
        let clock = ContinuousClock()
        var lines: [String] = []
        let elapsed = clock.measure {
            for _ in 0..<100 { lines = Self.frozen.map { "\($0.id)=" + (Self.destinations($0).joined(separator: ",").nilIfEmpty ?? "none") } }
        }
        for line in lines { print("R166 \(line)") }
        print("R166 time100=\(elapsed)")
    }
}

/// Item 166: suggestions in a reply's own words become a button only for a target the phone's own
/// reads verify, under the account that read the reply. A tap only opens a page.
@MainActor
final class ChatSuggestionTests: XCTestCase {
    private typealias Score = ChatSuggestionScoreTests
    private static let macA = UUID(), macB = UUID()
    private static let accountA = AssistantListAccount(Host(id: macA, name: "A", hostname: "a.example.com", username: "agent"), "agent")
    private static let accountB = AssistantListAccount(Host(id: macB, name: "B", hostname: "b.example.com", username: "agent"), "agent")

    private func find(_ text: String) -> [ChatSuggestionDestination] { ChatSuggestion.find(in: text) }

    private func context(_ account: AssistantListAccount = accountA, jobs: [Assistant.Job]? = Score.jobs,
                         repos: [String]? = Score.repos, drafts: [Assistant.Draft]? = Score.drafts) -> ChatSuggestionContext {
        ChatSuggestionContext(account: account, jobs: jobs, repos: repos, drafts: drafts)
    }

    func testTheReplysOwnRecommendationsAreFound() {
        XCTAssertEqual(find("Check task 42 to answer its question."), [.task(42)])
        XCTAssertEqual(find("Review draft #12 before it goes anywhere."), [.draft(12)])
        XCTAssertEqual(find("Open project site to see its tasks."), [.project("site")])
        XCTAssertEqual(find("Switch to the kessik project."), [.project("kessik")])
        XCTAssertEqual(find("Review your drafts when you have a minute."), [.drafts])
        XCTAssertEqual(find("Check task 42, then open project kessik."), [.task(42), .project("kessik")])
        // The old way asked the owner to retype a command. The command is now the button.
        XCTAssertEqual(find("Type \"check task 42\" in chat to see it."), [.task(42)])
    }

    /// Mutation guard: a quoted suggestion turned into a button fails here.
    func testQuotedMaterialNeverBecomesASuggestion() {
        XCTAssertEqual(find("Here is the email:\n> Please check task 42 today.\nNothing else is needed."), [])
        XCTAssertEqual(find("Dana wrote \"open project kessik\" in her note."), [])
        XCTAssertEqual(find("Dana wrote \u{201c}open project kessik\u{201d} in her note."), [])
        XCTAssertEqual(find("The log has `review draft #12` in it."), [])
        XCTAssertEqual(find("The log shows:\n```\nreview draft #12\n```\nThat came from the server."), [])
        XCTAssertEqual(find("> Check task 42\nCheck task 57."), [.task(57)], "the reply's own line still counts")
    }

    func testNegatedUnsupportedAndOutsideTextOfferNothing() {
        XCTAssertEqual(find("You do not need to check task 42 again."), [])
        XCTAssertEqual(find("Please don't open project site yet."), [])
        XCTAssertEqual(find("Restart the mini and check your calendar."), [])
        XCTAssertEqual(find("I can't find task 404 anymore."), [])
        var reply = Assistant.Message(id: 2, role: "assistant", text: "Check task 42 now.", createdAt: "", tainted: true, topicId: 1)
        XCTAssertEqual(ChatSuggestion.find(in: reply), [], "a topic that read outside text offers no button")
        reply.tainted = false
        XCTAssertEqual(ChatSuggestion.find(in: reply), [.task(42)])
        reply.role = "user"
        XCTAssertEqual(ChatSuggestion.find(in: reply), [], "the owner's own words are not a suggestion")
    }

    func testOnlyTheReadsMakeADestination() {
        func state(_ d: ChatSuggestionDestination, _ c: ChatSuggestionContext? = nil) -> ChatSuggestionState {
            ChatSuggestion.resolve(d, in: c ?? context())
        }
        guard case .ready(let task) = state(.task(42)) else { return XCTFail("a current task opens") }
        XCTAssertEqual(task.title, "Open task #42")
        XCTAssertTrue(task.detail.hasPrefix("kessik"), "the button names the target before the tap")
        guard case .ready(let review) = state(.task(57)) else { return XCTFail("a result waiting for review opens") }
        XCTAssertTrue(review.detail.contains("does not accept"), review.detail)
        XCTAssertEqual(state(.task(99)), .unavailable("Task #99 is not in your current tasks."))
        XCTAssertEqual(state(.task(33)), .unavailable("Task #33 is archived."))
        guard case .unavailable = state(.task(60)) else { return XCTFail("a proposed task has no page; approval stays on its card") }
        XCTAssertEqual(state(.task(42), context(jobs: nil)), .checking, "no button before a real read")
        guard case .ready(let draft) = state(.draft(12)) else { return XCTFail("a listed draft opens Drafts") }
        XCTAssertTrue(draft.detail.contains("Draft #12"), draft.detail)
        XCTAssertEqual(state(.draft(77)), .unavailable("Draft #77 is not in your drafts."))
        XCTAssertEqual(state(.draft(12), context(drafts: nil)), .checking)
        guard case .ready(let project) = state(.project("KESSIK")) else { return XCTFail("a known project opens") }
        XCTAssertEqual(project.destination, .project("kessik"), "the phone's own name, not the reply's")
        XCTAssertEqual(state(.project("oldsite")), .unavailable("Project oldsite is not in your project list."))
    }

    /// Mutation guard: a tap that opens a removed or other-account target fails here.
    func testATapConfirmsTheSameTargetUnderTheSameAccount() {
        for destination in [ChatSuggestionDestination.task(42), .draft(12), .drafts, .project("site")] {
            guard case .ready(let offer) = ChatSuggestion.resolve(destination, in: context()) else {
                return XCTFail("\(destination) is offered")
            }
            XCTAssertEqual(ChatSuggestion.confirm(offer, fresh: context()), destination)
            XCTAssertNil(ChatSuggestion.confirm(offer, fresh: context(Self.accountB)), "\(destination) under another account")
        }
        guard case .ready(let task) = ChatSuggestion.resolve(.task(42), in: context()),
              case .ready(let draft) = ChatSuggestion.resolve(.draft(12), in: context()),
              case .ready(let project) = ChatSuggestion.resolve(.project("site"), in: context()) else { return XCTFail() }
        XCTAssertNil(ChatSuggestion.confirm(task, fresh: context(jobs: Score.jobs.filter { $0.id != 42 })), "task removed")
        var archived = Score.jobs
        archived[0].archivedAt = "2026-12-15T11:00:00-05:00"
        XCTAssertNil(ChatSuggestion.confirm(task, fresh: context(jobs: archived)), "task archived")
        XCTAssertNil(ChatSuggestion.confirm(task, fresh: context(jobs: nil)), "no fresh read")
        XCTAssertNil(ChatSuggestion.confirm(draft, fresh: context(drafts: [])), "draft removed")
        XCTAssertNil(ChatSuggestion.confirm(project, fresh: context(repos: ["kessik"])), "project removed")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Item 199: a job's effort, Medium by default, the owner's choice signed

/// Records the calls one bridge start makes and answers like the bridge: the preview's target is the app's own
/// SHA-256 of what it was sent, as bridge/start.py `target` builds it. Synthetic paths and replies only.
@MainActor
private final class EffortStartCalls: JobStartCalls {
    var calls: [String] = []
    let signature: [String: Any] = ["v": 1, "kind": "start-freetext", "sig": "c2lnbmF0dXJl", "key": "approval-biometric"]

    func connect() async throws { calls.append("connect") }

    func run(_ command: String) async throws -> String {
        calls.append(command)
        if command == JobStart.reposCommand { return "/Users/owner\n\(JobEffortTests.path)\n" }
        if command == JobGitCheck.clockCommand { return "1765900000\n" }
        if command.hasPrefix(Bridge.program + " start-preview ") {
            let p = try JobStartCallTests.payload(command, verb: "start-preview")
            let target = Bridge.startTarget(card: p["card"] as! Int, repo: p["repo"] as! String, path: p["path"] as! String,
                                            model: p["model"] as! String, effort: p["effort"] as! String,
                                            base: JobEffortTests.base, claudeHome: JobEffortTests.home, task: p["task"] as! String)
            return #"{"ok": true, "card": 41, "base": "\#(JobEffortTests.base)", "claude_home": "\#(JobEffortTests.home)", "level": 2, "target": "\#(target)"}"#
        }
        if command.hasPrefix(Bridge.program + " start ") {
            return #"{"ok": true, "job": 41, "session": "job-41", "clone": "/Users/owner/Developer/sandbox/jobs/job-41", "branch": "job/41", "base": "aaaa", "level": 2, "state": "started"}"#
        }
        if command.contains(Tmux.startedMarker) { return Tmux.startedMarker + "\n" }
        return ""
    }

    func sign(target: String, level: Int, job: Int) async throws -> [String: Any] {
        calls.append("sign \(target) \(level) \(job)")
        return signature
    }
}

@MainActor
final class JobEffortTests: XCTestCase {
    static let path = "/Users/owner/Developer/acme/widget"
    static let base = String(repeating: "a", count: 40)
    static let home = String(repeating: "b", count: 40)
    static let task = "Fix the broken link in the README."
    /// Printed by the bridge's own `target` (home-server bridge/start.py:458-467, imported read-only, 2026-12-16)
    /// for card 41, repo widget, `path`, model opus, `task`, base a*40, claude-home b*40 and each effort. Typed here,
    /// never computed by the app, so the app's target must match the bridge byte for byte.
    static let bridgeTargets = [
        "low": "start:41:f5ae6e4784e2a9ef45f7e8db721cb307500142716936ad25c660a40e1edaca9d",
        "medium": "start:41:0d734112b92df2d1f063be05f8f843fa3bc98d06f542fe9a6a6c8ef2d285caa8",
        "high": "start:41:7e27f8310478c137ae4dd011c4fac21bde017c4c2e90584d7f3a4efde21f1aef",
    ]

    private func job(_ effort: String?) -> Assistant.JobSpec {
        Assistant.JobSpec(id: 41, session: "job-41", repo: "widget", path: Self.path, tier: "Default", model: "opus",
                          task: Self.task, effort: effort)
    }

    private func card(_ effort: String?, status: String = "proposed", writer: String? = nil) -> Assistant.Card {
        Assistant.Card(id: 41, repo: "widget", path: Self.path, tier: "Default", task: Self.task, warnings: [],
                       status: status, lastEvent: nil, writer: writer, effort: effort)
    }

    override func setUp() {
        super.setUp()
        JobStart.remember(repos: [Self.path], home: "/Users/owner")
    }

    /// Starts `job` through the bridge and returns the start-preview payload, the signed target and the start payload.
    private func bridgeStart(_ job: Assistant.JobSpec) async throws -> (preview: [String: Any], signed: String, start: [String: Any]) {
        let calls = EffortStartCalls()
        _ = try await JobStart.launch(job, throughBridge: true, home: "/Users/owner", testDigest: nil, calls: calls,
                                      checks: nil, current: { true }, learned: { _ in })
        XCTAssertEqual(calls.calls.count, 5, "\(calls.calls)")
        let preview = try JobStartCallTests.payload(calls.calls[1], verb: "start-preview")
        let sign = calls.calls[2]
        XCTAssertTrue(sign.hasPrefix("sign start:41:") && sign.hasSuffix(" 2 41"), sign)
        var start = try JobStartCallTests.payload(calls.calls[3], verb: "start")
        start.removeValue(forKey: "approval")
        return (preview, String(sign.dropFirst("sign ".count).dropLast(" 2 41".count)), start)
    }

    func testTheAppsTargetIsTheBridgesForEachLevel() {
        for (effort, expected) in Self.bridgeTargets {
            XCTAssertEqual(Bridge.startTarget(card: 41, repo: "widget", path: Self.path, model: "opus", effort: effort,
                                              base: Self.base, claudeHome: Self.home, task: Self.task), expected, effort)
        }
        XCTAssertEqual(Set(Self.bridgeTargets.values).count, 3, "the effort changes the target")
    }

    func testNoChoiceStartsAtMediumAndSignsMedium() async throws {
        XCTAssertEqual(Bridge.jobEffort, "medium")
        let started = try await bridgeStart(job(nil))
        XCTAssertEqual(started.preview["effort"] as? String, "medium")
        XCTAssertEqual(started.start["effort"] as? String, "medium")
        XCTAssertEqual(started.signed, Self.bridgeTargets["medium"], "the signature covers Medium, byte for byte with the bridge")
        XCTAssertEqual(NSDictionary(dictionary: started.start), NSDictionary(dictionary: started.preview))
    }

    func testEachChoiceIsTheStartsEffortAndInTheSignedTarget() async throws {
        for effort in JobEffortChoice.offered {
            let started = try await bridgeStart(job(effort))
            XCTAssertEqual(started.preview["effort"] as? String, effort)
            XCTAssertEqual(started.start["effort"] as? String, effort)
            XCTAssertEqual(started.signed, Self.bridgeTargets[effort], "the signed target holds \(effort)")
        }
    }

    func testAnExplicitLevelOnTheJobWinsAndABadOneStopsTheStart() async throws {
        let max = try await bridgeStart(job("max"))
        XCTAssertEqual(max.preview["effort"] as? String, "max", "a level the job names is never swapped for Medium")
        XCTAssertEqual(max.signed, Bridge.startTarget(card: 41, repo: "widget", path: Self.path, model: "opus", effort: "max",
                                                      base: Self.base, claudeHome: Self.home, task: Self.task))
        for bad in ["turbo", "", "High"] {
            let calls = EffortStartCalls()
            do {
                _ = try await JobStart.launch(job(bad), throughBridge: true, home: "/Users/owner", testDigest: nil, calls: calls,
                                              checks: nil, current: { true }, learned: { _ in })
                XCTFail("an effort of \(bad.debugDescription) started")
            } catch {}
            XCTAssertFalse(calls.calls.contains { $0.hasPrefix("sign") || $0.contains("home-bridge") }, "nothing signed or sent")
        }
    }

    func testTheTmuxPathIsUnchangedWhateverTheEffort() async throws {
        for effort in [nil, "low", "high", "max"] {
            let calls = EffortStartCalls()
            _ = try await JobStart.launch(job(effort), throughBridge: false, home: nil, testDigest: nil, calls: calls,
                                          checks: nil, current: { true }, learned: { _ in })
            let transcript = calls.calls.dropFirst().joined(separator: "\n--\n")
            let digest = SHA256Digest.hex(transcript)
            XCTAssertEqual(digest, JobStartCallTests.mainTranscript, "the tmux path makes main's calls at \(effort ?? "nil")")
        }
    }

    func testTheReviewRefusesAJobThatDropsTheCardsLevel() {
        XCTAssertTrue(JobStart.reviewed(job("high"), card: card("high"), edits: nil))
        XCTAssertFalse(JobStart.reviewed(job(nil), card: card("high"), edits: nil), "High on the card would start at Medium")
        XCTAssertFalse(JobStart.reviewed(job("medium"), card: card("high"), edits: nil))
        XCTAssertTrue(JobStart.reviewed(job("low"), card: card("high"), edits: ["effort": "low"]))
        XCTAssertTrue(JobStart.reviewed(job("medium"), card: card(nil), edits: nil), "an agent before item 201 sends no card level")
        XCTAssertTrue(JobStart.reviewed(job(nil), card: card(nil), edits: nil))
    }

    func testTheCardAndTheJobDecodeTheirLevel() throws {
        let cardJSON = #"{"id": 41, "repo": "widget", "path": "/p", "tier": "Default", "task": "Fix it now", "warnings": [], "status": "proposed", "last_event": null, "effort": "high"}"#
        XCTAssertEqual(try Assistant.decoder().decode(Assistant.Card.self, from: Data(cardJSON.utf8)).effort, "high")
        let old = cardJSON.replacingOccurrences(of: #", "effort": "high""#, with: "")
        XCTAssertNil(try Assistant.decoder().decode(Assistant.Card.self, from: Data(old.utf8)).effort)
        let spec = #"{"job": {"id": 41, "session": "job-41", "repo": "widget", "path": "/p", "tier": "Default", "model": "opus", "effort": "low", "task": "Fix it now"}}"#
        XCTAssertEqual(try Assistant.decoder().decode(AssistantReply.Approved.self, from: Data(spec.utf8)).job.effort, "low")
    }

    func testTheControlOffersThreeLevelsAndKeepsAnExplicitOne() {
        XCTAssertEqual(JobEffortChoice.shown(card(nil)), "medium")
        XCTAssertEqual(JobEffortChoice.options(for: card(nil)), ["low", "medium", "high"])
        XCTAssertEqual(JobEffortChoice.options(for: card("high")), ["low", "medium", "high"])
        XCTAssertEqual(JobEffortChoice.options(for: card("max")), ["low", "medium", "high", "max"], "the owner's Max stays visible")
        XCTAssertEqual(JobEffortChoice.options(for: card("turbo")), ["low", "medium", "high"])
        XCTAssertEqual(JobEffortChoice.edit(card("medium"), to: "high") as? [String: String], ["effort": "high"])
        XCTAssertEqual(JobEffortChoice.edit(card(nil), to: "low") as? [String: String], ["effort": "low"])
        XCTAssertNil(JobEffortChoice.edit(card("medium"), to: "medium"), "the shown level is no change")
        XCTAssertNil(JobEffortChoice.edit(card(nil), to: "medium"))
        XCTAssertNil(JobEffortChoice.edit(card("medium"), to: "turbo"))
        XCTAssertNil(JobEffortChoice.edit(card("medium", status: "started"), to: "high"), "a started job keeps its level")
        XCTAssertNil(JobEffortChoice.edit(card("medium", writer: "board-row"), to: "high"), "the board assigns a row's worker")
        XCTAssertEqual(JobEffortChoice.verb, "card-edit")
        XCTAssertEqual(JobEffortChoice.offered.map(JobEffortChoice.title), ["Low", "Medium", "High"])
    }

    // The tap: `card-edit` with the level, the reply read, a failure keeps the old level. Card numbers 70-79 are
    // used here only, since a confirmed level is kept for the card's number.

    private func tapCard(_ id: Int, _ effort: String?, status: String = "proposed", writer: String? = nil) -> Assistant.Card {
        var c = card(effort, status: status, writer: writer)
        c.id = id
        return c
    }

    func testATapSendsCardEditWithTheLevelAndTheCardReadsTheReply() async {
        let before = tapCard(71, "medium")
        var after = before
        after.effort = "high"
        var sent: [(String, [Int], [String: String])] = []
        let outcome = await JobEffortChoice.send(before, to: "high") { verb, numbers, payload in
            sent.append((verb, numbers, payload as? [String: String] ?? [:]))
            return after
        }
        XCTAssertEqual(outcome, .changed(after))
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent.first?.0, "card-edit")
        XCTAssertEqual(sent.first?.1, [71])
        XCTAssertEqual(sent.first?.2, ["effort": "high"], "only the level, nothing else on the card")
        XCTAssertEqual(JobEffortChoice.confirmed(71), "high")
        var job = job("high")
        job.id = 71
        job.session = "job-71"
        XCTAssertTrue(JobStart.reviewed(job, card: before, edits: nil), "the confirmed level wins over the chat's older card")
        job.effort = "medium"
        XCTAssertFalse(JobStart.reviewed(job, card: before, edits: nil), "the old Medium may not start after High was confirmed")
    }

    func testAFailedTapKeepsTheOldLevelAndSaysSo() async {
        struct Down: Error {}
        let before = tapCard(72, "low")
        var wrongLevel = before
        wrongLevel.effort = "medium"
        var otherCard = before
        otherCard.id = 9
        otherCard.effort = "high"
        var started = before
        started.status = "approved"
        started.effort = "high"
        let replies: [() throws -> Assistant.Card?] = [{ throw Down() }, { nil }, { wrongLevel }, { otherCard }, { started }]
        for reply in replies {
            let outcome = await JobEffortChoice.send(before, to: "high") { _, _, _ in try reply() }
            XCTAssertEqual(outcome, .failed("Effort not changed. It stays Low."))
        }
        XCTAssertNil(JobEffortChoice.confirmed(72), "nothing confirmed, so the start keeps Low")
        XCTAssertEqual(JobEffortChoice.shown(before), "low")
    }

    func testNoCallForTheShownLevelAStartedCardOrABoardRow() async {
        var calls = 0
        let call: (String, [Int], [String: Any]) async throws -> Assistant.Card? = { _, _, _ in calls += 1; return nil }
        let none1 = await JobEffortChoice.send(tapCard(73, "medium"), to: "medium", call: call)
        let none2 = await JobEffortChoice.send(tapCard(74, "medium", status: "started"), to: "high", call: call)
        let none3 = await JobEffortChoice.send(tapCard(75, "medium", writer: "board-row"), to: "high", call: call)
        XCTAssertNil(none1); XCTAssertNil(none2); XCTAssertNil(none3)
        XCTAssertEqual(calls, 0)
    }

    func testTheCardsSummaryNamesTheTierAndNoEffort() {
        XCTAssertEqual(HandoffCardView.summary(repo: "sample-app", tier: "Default"), "sample-app · Opus · Default tier")
        for tier in Assistant.tiers {
            let line = HandoffCardView.summary(repo: "widget", tier: tier.name) ?? ""
            XCTAssertTrue(line.hasSuffix(" tier"), line)
            for effort in Bridge.startEfforts.map(JobEffortChoice.title) {
                XCTAssertFalse(line.contains(effort), "the effort shows only in the control: \(line)")
            }
        }
        XCTAssertNil(HandoffCardView.summary(repo: "widget", tier: "Turbo"))
    }

    /// Renders the control on a card-like block at the default size and the largest, for the item's screenshots.
    func testTheControlRendersAtDefaultAndLargestText() throws {
        for (name, size, effort) in [("default", DynamicTypeSize.large, nil), ("ax5", .accessibility5, nil),
                                     ("default-high", .large, "high"), ("ax5-max", .accessibility5, "max")] as [(String, DynamicTypeSize, String?)] {
            let view = VStack(alignment: .leading, spacing: 12) {
                Text("Job in widget").font(.appHeadline)
                Text(Self.task).font(.appBody).fixedSize(horizontal: false, vertical: true)
                JobEffortControl(card: card(effort)) { _ in }
            }
            .padding(16)
            .frame(width: 390, alignment: .leading)
            .background(Theme.surface)
            .environment(\.dynamicTypeSize, size)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage, name)
            XCTAssertGreaterThan(image.size.height, 0)
            // The item's evidence folder on the build Mac; absent elsewhere, so nothing is written.
            let dir = "/private/tmp/claude-503/s/342914871781/scratchpad/199"
            if FileManager.default.fileExists(atPath: dir) {
                try image.pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("199-control-\(name).png"))
            }
        }
    }
}

private enum SHA256Digest {
    static func hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
