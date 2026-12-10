import SwiftUI
import XCTest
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
