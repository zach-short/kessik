import Observation
import SwiftUI

/// The four cards a chat reply can name (home-server item 187). The reply carries only the name;
/// the phone fetches the data with the verb and draws it here. The model never sees the data.
enum ChatCardKind: String, CaseIterable, Equatable {
    case jobs, drafts, facts, health

    /// The verb that feeds the card. Each one only reads.
    var verb: String { rawValue }

    /// The numbers the verb takes: the drafts page asks for 50, so the card counts the same list.
    var numbers: [Int] { self == .drafts ? [50] : [] }

    var title: String {
        switch self {
        case .jobs: "Active tasks"
        case .drafts: "Drafts"
        case .facts: "About me"
        case .health: "Health digest"
        }
    }

    /// The starter chip text. Item 187 gives each of these a fixed reply that names this card.
    var starter: String { self == .jobs ? "Active jobs" : title }

    var icon: String {
        switch self {
        case .jobs: "hammer"
        case .drafts: "envelope"
        case .facts: "person.text.rectangle"
        case .health: "waveform.path.ecg"
        }
    }

    /// Where See all goes. It only opens a page; it never changes data.
    var seeAll: ChatCardDestination {
        switch self {
        case .jobs: .page(.jobs)
        case .drafts: .page(.drafts)
        case .facts: .page(.facts)
        case .health: .healthSheet
        }
    }

    var emptyText: String {
        switch self {
        case .jobs: "No tasks are running now."
        case .drafts: "No shadow drafts yet."
        case .facts: "No facts yet. Tell the assistant something to remember."
        case .health: "No health report yet."
        }
    }

    var errorText: String { "Could not load \(title.lowercased()). Pull down to try again." }
}

/// The one thing a card can open. A card has no approve, send or delete control.
enum ChatCardDestination: Equatable {
    case page(AssistantRoute)
    case healthSheet
}

/// What a verb returned for a card.
enum ChatCardData: Equatable {
    case jobs([Assistant.Job])
    case drafts([Assistant.Draft])
    case facts([Assistant.Fact])
    case health(Assistant.Health)
}

/// One row of a card: a status dot, a title, one muted line and a status chip. Display values only.
struct ChatCardRow: Equatable, Identifiable {
    enum Tone: Equatable { case good, attention, quiet }

    enum Status: Equatable {
        /// The job's own chip, as the Jobs page draws it.
        case job(String, lastEvent: String? = nil)
        case label(String, icon: String?, tone: Tone)
    }

    var id: String
    var tone: Tone
    var title: String
    var line: String
    var status: Status
}

/// The text of a ready card: a short muted note and at most five rows.
struct ChatCardContent: Equatable {
    static let maxRows = 5

    var note: String
    var rows: [ChatCardRow]

    var isEmpty: Bool { rows.isEmpty }

    /// Plain values, so it tests without the app. `checked` is when the data came; `now` is the clock.
    static func make(_ data: ChatCardData, checked: Date, now: Date = .now) -> ChatCardContent {
        switch data {
        case .jobs(let jobs):
            let active = jobs.filter { ["approved", "started", "waiting"].contains($0.status) }
            let waiting = active.filter { $0.status == "waiting" && !JobLook.finishedTurn($0.lastEvent) }.count
            let note = waiting > 0 ? "\(active.count) active, \(waiting) waiting for you" : "\(active.count) active"
            let rows = active.prefix(maxRows).map { job in
                ChatCardRow(id: "job-\(job.id)", tone: jobTone(job.status, lastEvent: job.lastEvent), title: job.repo,
                            line: job.task, status: .job(job.status, lastEvent: job.lastEvent))
            }
            return ChatCardContent(note: note, rows: Array(rows))
        case .drafts(let drafts):
            let open = drafts.filter { $0.review == nil }
            let ordered = open + drafts.filter { $0.review != nil }
            let note = open.count == 1 ? "1 draft to review" : "\(open.count) drafts to review"
            let rows = ordered.prefix(maxRows).map { draft in
                ChatCardRow(id: "draft-\(draft.id)", tone: draftTone(draft), title: draft.subject.isEmpty ? "(no subject)" : draft.subject,
                            line: [draft.accountLabel, draft.sender].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                            status: draftStatus(draft))
            }
            return ChatCardContent(note: note, rows: Array(rows))
        case .facts(let facts):
            let note = facts.count == 1 ? "1 fact it keeps" : "\(facts.count) facts it keeps"
            let rows = facts.prefix(maxRows).map { fact in
                ChatCardRow(id: "fact-\(fact.id)", tone: .quiet, title: fact.text,
                            line: [fact.topic, Assistant.shortTime(fact.updatedAt)].filter { !$0.isEmpty }.joined(separator: " · "),
                            status: .label(fact.source == "chat" ? "From a chat" : "Added by you", icon: nil, tone: .quiet))
            }
            return ChatCardContent(note: note, rows: Array(rows))
        case .health(let health):
            return ChatCardContent(note: checkedNote(checked, now: now), rows: healthRows(health))
        }
    }

    static func checkedNote(_ checked: Date, now: Date) -> String {
        now.timeIntervalSince(checked) < 60 ? "Checked just now"
            : "Checked at \(checked.formatted(date: .omitted, time: .shortened))"
    }

    static func healthRows(_ h: Assistant.Health) -> [ChatCardRow] {
        func model(_ id: String, _ title: String, _ line: String, ok: Bool) -> ChatCardRow {
            ChatCardRow(id: id, tone: ok ? .good : .attention, title: title, line: line,
                        status: .label(ok ? "Ready" : "Down", icon: ok ? "checkmark" : "xmark", tone: ok ? .good : .attention))
        }
        var loopLine = "No run yet"
        var loopTone = ChatCardRow.Tone.good
        if let run = h.lastRun {
            let when = run.finishedAt.map(Assistant.shortTime) ?? "running now"
            let errors = run.errors ?? 0
            loopLine = "Last run \(when) · \(run.drafts ?? 0) drafts, \(errors) errors"
            if errors > 0 { loopTone = .attention }
        }
        var macParts: [String] = []
        if let load = h.load.first { macParts.append(String(format: "Load %.2f", load)) }
        macParts.append("\(h.diskFreeGb) GB free")
        if let up = h.uptimeHours { macParts.append(up >= 48 ? "up \(Int(up / 24)) days" : "up \(Int(up)) hours") }
        let lowDisk = h.diskFreeGb < 10
        return [
            model("primary", "Primary model", "Answers your chats", ok: h.primaryModel),
            model("router", "Router model", "Sorts mail and messages", ok: h.routerModel),
            ChatCardRow(id: "loop", tone: loopTone, title: "Mail loop", line: loopLine,
                        status: .label(h.loopMode == "live" ? "Live" : "Shadow", icon: nil, tone: .quiet)),
            ChatCardRow(id: "mac", tone: lowDisk ? .attention : .good, title: "Mac", line: macParts.joined(separator: " · "),
                        status: .label(lowDisk ? "Low disk" : (h.jobsRunning == 1 ? "1 job running" : "\(h.jobsRunning) jobs running"), icon: nil,
                                       tone: lowDisk ? .attention : .quiet)),
        ]
    }

    private static func jobTone(_ status: String, lastEvent: String?) -> ChatCardRow.Tone {
        switch status {
        case "started": .good
        case "waiting": JobLook.finishedTurn(lastEvent) ? .quiet : .attention
        default: .quiet
        }
    }

    private static func draftTone(_ draft: Assistant.Draft) -> ChatCardRow.Tone {
        guard let review = draft.review else { return .attention }
        return review.verdict == "good" ? .good : .quiet
    }

    private static func draftStatus(_ draft: Assistant.Draft) -> ChatCardRow.Status {
        guard let review = draft.review else {
            return draft.urgent ? .label("Urgent", icon: "exclamationmark", tone: .attention)
                : .label("To review", icon: nil, tone: .attention)
        }
        return review.verdict == "good" ? .label("Marked good", icon: "hand.thumbsup.fill", tone: .good)
            : .label("Marked bad", icon: "hand.thumbsdown.fill", tone: .quiet)
    }
}

/// The card data of one chat screen, one entry for each kind, so two replies that name the same
/// card share one fetch. A card loads when it appears and on pull to refresh; nothing polls.
@MainActor
@Observable
final class ChatCardFeed {
    /// Nil when no Mac is chosen.
    typealias Fetch = (ChatCardKind) async throws -> ChatCardData?

    struct Entry: Equatable {
        var data: ChatCardData?
        var checked: Date?
        var loading = false
        var failed = false
        var offline = false
    }

    private(set) var entries: [ChatCardKind: Entry] = [:]

    func entry(_ kind: ChatCardKind) -> Entry { entries[kind] ?? Entry() }

    /// A card that appears again within this time keeps its data and does not fetch.
    static let freshFor: TimeInterval = 45

    /// Fetches one card unless a fetch of it runs now. Without `force` (a card that appears), a
    /// card checked less than `freshFor` ago is not fetched again; pull to refresh and Try again force.
    func load(_ kind: ChatCardKind, force: Bool = false, now: Date = .now, using fetch: Fetch) async {
        var e = entry(kind)
        guard !e.loading else { return }
        if !force, let checked = e.checked, now.timeIntervalSince(checked) < Self.freshFor { return }
        e.loading = true
        entries[kind] = e
        do {
            if let data = try await fetch(kind) {
                e.data = data
                e.checked = .now
                e.failed = false
                e.offline = false
            } else {
                e.offline = true
            }
        } catch {
            e.failed = true
        }
        e.loading = false
        withAnimation(Theme.Motion.fade) { entries[kind] = e }
    }

    /// Fetches every card the chat shows, one after the other on the one login.
    func reload(_ kinds: [ChatCardKind], using fetch: Fetch) async {
        for kind in kinds { await load(kind, force: true, using: fetch) }
    }

    /// Puts data in place without a fetch (previews and tests).
    func set(_ kind: ChatCardKind, _ data: ChatCardData, checked: Date = .now) {
        entries[kind] = Entry(data: data, checked: checked)
    }

    /// The one state of a card. Old data stays on screen while a new fetch runs; a card with no
    /// data yet shows skeleton rows.
    func state(_ kind: ChatCardKind, retry: CalmAction? = nil, now: Date = .now) -> (PageState, ChatCardContent?) {
        let e = entry(kind)
        if let data = e.data, let checked = e.checked {
            let content = ChatCardContent.make(data, checked: checked, now: now)
            return content.isEmpty ? (.empty(kind.emptyText, nil), nil) : (.ready(content.note), content)
        }
        let state = PageState.pick(offline: e.offline, offlineText: ChatOutbox.noMacNotice,
                                   loading: e.loading || (!e.failed && !e.offline), loadingText: "Loading",
                                   failed: e.failed, errorText: kind.errorText, errorAction: retry,
                                   isEmpty: false, emptyText: "", readyText: "")
        return (state, nil)
    }
}

/// One action a card can offer: a title, the work it does and the plain words for its failure.
/// The work sends one request. Nothing here approves anything: a signed approval stays Face ID and a signature.
struct ChatCardAction {
    var title: String
    /// What the person reads when the work throws, as one sentence ("Could not save the draft.").
    var failureText: String
    var perform: () async throws -> Void
}

/// The actions a card carries and what decides whether the person has moved on.
struct ChatCardActions {
    var primary: ChatCardAction
    /// "Not now" or "Hide". It goes away once the card is passed or its action is done.
    var secondary: CalmAction?
    /// A newer message exists in the same topic (the chat sets this).
    var newerMessageExists = false
    /// An approval card whose job still waits for the owner. It is never passed.
    var waitsForOwner = false
    /// The state line that replaces the card's note after the action succeeds.
    var doneLine = "Done"
    /// Item 106: the Undo in the done state. It runs once; the line after it is `undoneLine`.
    var undo: ChatCardAction?
    var undoneLine = "Undone"

    var isPassed: Bool { ChatCardRules.isPassed(newerMessageExists: newerMessageExists, waitsForOwner: waitsForOwner) }
}

/// The rules for a card whose person moved on, as plain values so they test without the app.
enum ChatCardRules {
    /// A card is passed when a newer message exists in its topic, unless it is an approval that
    /// waits for the owner: such a card keeps every button it has.
    static func isPassed(newerMessageExists: Bool, waitsForOwner: Bool) -> Bool {
        newerMessageExists && !waitsForOwner
    }

    /// True when a message newer than the card's own exists in the same topic. Ids only grow.
    static func newerMessageExists(cardMessageID: Int, topicMessageIDs: [Int]) -> Bool {
        topicMessageIDs.contains { $0 > cardMessageID }
    }
}

/// The run of one card action: idle, running, done or failed. A tap while the work runs or after
/// it is done sends nothing, so a double tap sends once. A retry sends the same request once.
@MainActor
@Observable
final class ChatCardActionModel {
    enum Phase: Equatable { case idle, running, done, failed }

    private(set) var phase: Phase = .idle
    /// The plain sentence of the last failure; nil when the last run did not fail.
    private(set) var failure: String?
    /// Each goes up once per success or failure. The check bounce and the haptics watch them.
    private(set) var successes = 0
    private(set) var failures = 0
    /// True once the done state's Undo has run. It runs once, so the button goes away.
    private(set) var undone = false
    /// The plain sentence when the Undo threw.
    private(set) var undoFailure: String?

    private var last: ChatCardAction?
    private var task: Task<Void, Never>?

    init() {}

    /// A model already in one phase, for previews and the render test.
    init(phase: Phase, failure: String? = nil) {
        self.phase = phase
        self.failure = failure
    }

    /// Starts the action. It returns at once; the phase changes to running before it returns.
    func tap(_ action: ChatCardAction) {
        guard phase == .idle || phase == .failed else { return }
        last = action
        phase = .running
        failure = nil
        task = Task { [weak self] in
            do {
                try await action.perform()
                self?.phase = .done
                self?.successes += 1
            } catch {
                self?.phase = .failed
                self?.failure = action.failureText
                self?.failures += 1
            }
        }
    }

    /// Runs the Undo of a done action, once. Without a done run, or after an Undo, it does nothing.
    func undo(_ action: ChatCardAction) {
        guard phase == .done, !undone, !undoing else { return }
        undoing = true
        undoFailure = nil
        task = Task { [weak self] in
            do {
                try await action.perform()
                self?.undone = true
            } catch {
                self?.undoFailure = action.failureText
            }
            self?.undoing = false
        }
    }

    private var undoing = false

    /// Sends the same request again, once. Without a failed run it does nothing.
    func retry() {
        guard phase == .failed, let last else { return }
        tap(last)
    }

    /// Waits for the run that is in flight (tests).
    func finish() async { await task?.value }
}

/// The action row of a card. The primary button is a capsule of one width in every state: it holds
/// its label, a small spinner while the work runs, or a check once the work is done. A passed card
/// drops the secondary button with a fade and the primary grows to the full width.
struct ChatCardActionBar: View {
    var actions: ChatCardActions
    var model: ChatCardActionModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true

    private var showsSecondary: Bool {
        actions.secondary != nil && !actions.isPassed && model.phase != .done
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            let buttons = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Theme.Space.s))
                : AnyLayout(HStackLayout(spacing: Theme.Space.s))
            buttons {
                if showsSecondary, let secondary = actions.secondary {
                    Button(secondary.title, action: secondary.run)
                        .buttonStyle(.calmPlain)
                        .disabled(model.phase == .running)
                        .transition(.opacity.animation(reduceMotion ? nil : Theme.Motion.fade))
                }
                primary
            }
            .animation(reduceMotion ? nil : Theme.Motion.standard, value: showsSecondary)
            if model.phase == .done {
                doneRow
                    .transition(.opacity)
            }
            if model.phase == .failed, let failure = model.failure {
                failureRow(failure)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .animation(reduceMotion ? nil : Theme.Motion.fade, value: model.phase)
        .sensoryFeedback(trigger: model.successes) { _, _ in hapticsEnabled ? .success : nil }
        .sensoryFeedback(trigger: model.failures) { _, _ in hapticsEnabled ? .error : nil }
    }

    /// The done line, with the Undo that item 106 adds. After the Undo the line says so and the
    /// button goes away: the old value is written once.
    private var doneRow: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            layout {
                Text(model.undone ? actions.undoneLine : actions.doneLine)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let undo = actions.undo, !model.undone {
                    Button("Undo") { model.undo(undo) }
                        .buttonStyle(.calmPlain)
                }
            }
            if let failure = model.undoFailure {
                Text(failure)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var primary: some View {
        Button { model.tap(actions.primary) } label: {
            ZStack {
                // The title stays in the layout, hidden, so the capsule never changes width.
                Text(actions.primary.title).opacity(model.phase == .idle || model.phase == .failed ? 1 : 0)
                if model.phase == .running {
                    ProgressView().tint(.white)
                }
                if model.phase == .done {
                    Image(systemName: "checkmark")
                        .symbolEffect(.bounce, options: reduceMotion ? .nonRepeating.speed(1) : .nonRepeating, value: model.successes)
                }
            }
        }
        .buttonStyle(.calmPrimary)
        .disabled(model.phase == .running || model.phase == .done)
        .accessibilityLabel(model.phase == .done ? "\(actions.primary.title), done" : actions.primary.title)
        .accessibilityValue(model.phase == .running ? "Working" : "")
    }

    private func failureRow(_ text: String) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            Text(text)
                .font(.appFootnote)
                .foregroundStyle(Theme.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button("Try again") { model.retry() }
                .buttonStyle(.calmPlain)
        }
        .transition(.opacity)
    }
}

/// A card under the assistant message that names it: a title, a short muted note, up to five rows
/// and a See all row that opens the full page. It has no approve, send or delete control; approvals
/// stay on the signed card flow.
struct ChatCardView: View {
    @Environment(\.openAgentTarget) private var openTarget
    var kind: ChatCardKind
    var feed: ChatCardFeed
    var fetch: ChatCardFeed.Fetch
    /// See all for the health card, which is a sheet, not a page.
    var openHealth: () -> Void = {}
    /// Nil for the four read-only cards of item 78, which carry no action.
    var actions: ChatCardActions?

    @State private var run = ChatCardActionModel()

    var body: some View {
        // Once a minute, so "Checked just now" turns into the time it was checked.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            card(now: context.date)
        }
        .accessibilityElement(children: .contain)
        .task { await feed.load(kind, using: fetch) }
    }

    private func card(now: Date) -> some View {
        let shown = feed.state(kind, retry: CalmAction("Try again", role: .plain) { reload() }, now: now)
        let state = shown.0
        let content = shown.1
        return CalmCard(header: CardHeaderRow(icon: kind.icon, title: kind.title, subtitle: note(state))) {
            switch state.kind {
            case .loading:
                ForEach(0..<3, id: \.self) { ChatCardSkeletonRow(index: $0) }
            case .ready:
                ForEach(content?.rows ?? []) { ChatCardRowView(row: $0) }
            case .empty, .offline, .error:
                CalmState(state)
            }
            if state.kind == .ready || state.kind == .empty { seeAll }
            if let actions, state.kind == .ready { ChatCardActionBar(actions: actions, model: run) }
        }
    }

    private func note(_ state: PageState) -> String? {
        state.kind == .ready ? state.sentence : nil
    }

    private func reload() {
        Task { await feed.load(kind, force: true, using: fetch) }
    }

    @ViewBuilder
    private var seeAll: some View {
        switch kind.seeAll {
        case .page(.jobs):
            Button { openTarget(.tab(.tasks)) } label: { seeAllLabel }
                .buttonStyle(.rowPress(in: Rectangle()))
        case .page(let route):
            NavigationLink(value: route) { seeAllLabel }
                .buttonStyle(.rowPress(in: Rectangle()))
        case .healthSheet:
            Button(action: openHealth) { seeAllLabel }
                .buttonStyle(.rowPress(in: Rectangle()))
        }
    }

    private var seeAllLabel: some View {
        HStack {
            Text("See all")
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(Theme.textQuaternary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityLabel("See all \(kind.title.lowercased())")
    }
}

/// One row of a chat card. It is not a button: only See all opens anything.
struct ChatCardRowView: View {
    var row: ChatCardRow

    @Environment(\.dynamicTypeSize) private var typeSize

    /// At accessibility sizes the chip goes under the text, and the text wraps in full.
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: stacked ? .firstTextBaseline : .center, spacing: Theme.Space.m) {
            Circle()
                .fill(Self.color(row.tone))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            let layout = stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
                : AnyLayout(HStackLayout(spacing: Theme.Space.m))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.appSubheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(stacked ? nil : 1)
                        .truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: stacked)
                    if !row.line.isEmpty {
                        Text(row.line)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(stacked ? nil : 1)
                            .fixedSize(horizontal: false, vertical: stacked)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                switch row.status {
                case .job(let status, let lastEvent): JobStatus(status: status, lastEvent: lastEvent)
                case .label(let text, let icon, let tone): Chip(text: text, icon: icon, color: Self.chipColor(tone))
                }
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    static func color(_ tone: ChatCardRow.Tone) -> Color {
        switch tone {
        case .good: Theme.online
        case .attention: Theme.warning
        case .quiet: Theme.textQuaternary
        }
    }

    static func chipColor(_ tone: ChatCardRow.Tone) -> Color {
        switch tone {
        case .good: Theme.online
        case .attention: Theme.warning
        case .quiet: Theme.textSecondary
        }
    }
}

/// A grey row in the shape of `ChatCardRowView`, shown while a card loads in place of a spinner.
/// It pulses gently unless Reduce Motion is on.
struct ChatCardSkeletonRow: View {
    var index: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var titleHeight: CGFloat = 12
    @ScaledMetric(relativeTo: .footnote) private var lineHeight: CGFloat = 10
    @State private var dim = false

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Circle().fill(Theme.surfaceRaised).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Capsule().fill(Theme.surfaceRaised)
                    .frame(height: titleHeight)
                    .frame(maxWidth: index.isMultiple(of: 2) ? 160 : 120, alignment: .leading)
                Capsule().fill(Theme.surfaceRaised)
                    .frame(height: lineHeight)
                    .frame(maxWidth: index.isMultiple(of: 2) ? 200 : 170, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Capsule().fill(Theme.surfaceRaised).frame(width: 64, height: 22)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .opacity(dim ? 0.55 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { dim = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

/// The four starter chips of an empty chat. A tap sends the chip's text as a normal message.
struct ChatStarterChips: View {
    var send: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    /// One column at accessibility sizes, where a chip's text may take two lines.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Space.s) {
            ForEach(ChatCardKind.allCases, id: \.self) { kind in
                Button { send(kind.starter) } label: {
                    Label(kind.starter, systemImage: kind.icon)
                        .font(.appSubheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, Theme.Space.m)
                        .padding(.vertical, Theme.Space.xs)
                        .background(Theme.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.cardStroke))
                        .contentShape(Capsule())
                }
                .buttonStyle(.press)
            }
        }
    }
}

// MARK: - Item 166: suggestions a reply makes in its own words

/// Where a suggestion in a reply can take the owner. Every case only opens a page: none approves,
/// sends, archives or changes anything. A tap on the page it opens is a separate decision.
enum ChatSuggestionDestination: Hashable {
    /// One task's page, by its number on the mini. Opening a result does not accept it.
    case task(Int)
    /// The Drafts page, for one draft by its number. The page lists it; nothing is sent.
    case draft(Int)
    /// The Drafts page.
    case drafts
    /// The Tasks tab grouped to one project, as the drawer's project row opens it.
    case project(String)

    /// True when the drafts read checks it or fills in its count.
    var needsDrafts: Bool {
        switch self {
        case .draft, .drafts: true
        case .task, .project: false
        }
    }
}

/// What the phone knows when it checks a suggestion: the account it read under and its reads.
/// A nil list was not read for this account, so nothing that needs it is offered yet.
struct ChatSuggestionContext: Equatable {
    var account: AssistantListAccount
    var jobs: [Assistant.Job]?
    var repos: [String]?
    var drafts: [Assistant.Draft]?
}

/// A verified suggestion: the button names its target before the tap.
struct ChatSuggestionOffer: Hashable {
    var destination: ChatSuggestionDestination
    /// The account the target was verified under. A tap under another account opens nothing.
    var account: AssistantListAccount
    var title: String
    var detail: String
    var symbol: String
}

/// What the chat shows for one suggestion.
enum ChatSuggestionState: Equatable {
    /// A button that opens the target.
    case ready(ChatSuggestionOffer)
    /// The read that verifies it has not come back. No button yet.
    case checking
    /// The reply named a target the phone cannot verify. A plain line says so; no button.
    case unavailable(String)
}

/// Item 166. Finds what a reply recommends opening (a task, a draft, the drafts, a project) in the
/// reply's own words, checks each against the phone's own reads and confirms it again at the tap.
/// Quoted material, code, a negated sentence and a reply whose topic read outside text never
/// become a button. The model's text names a target; only the phone's reads make it a destination.
enum ChatSuggestion {
    static let maxOffers = 3

    /// The destinations a reply recommends, in order, without duplicates. Plain values only.
    static func find(in message: Assistant.Message) -> [ChatSuggestionDestination] {
        // Outside text (mail, a page, a file) can carry instructions; a topic that read any gets none.
        guard message.role == "assistant", message.tainted != true, message.card == nil,
              message.proposal == nil, message.cardKind == nil else { return [] }
        return find(in: message.text)
    }

    static func find(in text: String) -> [ChatSuggestionDestination] {
        let clean = ownWords(text).lowercased()
        var found: [(Int, ChatSuggestionDestination)] = []
        func scan(_ pattern: String, _ make: (String) -> ChatSuggestionDestination?) {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
            let ns = clean as NSString
            for match in regex.matches(in: clean, range: NSRange(location: 0, length: ns.length)) {
                guard !negated(ns.substring(to: match.range.location)) else { continue }
                let value = match.numberOfRanges > 1 && match.range(at: 1).location != NSNotFound
                    ? ns.substring(with: match.range(at: 1)) : ""
                if let destination = make(value) { found.append((match.range.location, destination)) }
            }
        }
        let verb = #"\b(?:check|review|open|look at|see|inspect|answer|read|go to|switch to|follow up on)\s+(?:on\s+)?"#
        scan(verb + #"(?:the\s+)?(?:task|job)\s*#?(\d{1,9})\b"#) { Int($0).map(ChatSuggestionDestination.task) }
        scan(verb + #"(?:the\s+)?(?:shadow\s+)?draft\s*#?(\d{1,9})\b"#) { Int($0).map(ChatSuggestionDestination.draft) }
        scan(verb + #"(?:the\s+|your\s+)?(?:shadow\s+)?drafts?\b(?!\s*#?\d)"#) { _ in .drafts }
        scan(verb + #"(?:the\s+)?project\s+([a-z0-9][a-z0-9._-]*)"#) { project($0) }
        scan(verb + #"(?:the\s+)?([a-z0-9][a-z0-9._-]*)\s+project\b"#) { project($0) }
        var out: [ChatSuggestionDestination] = []
        for (_, destination) in found.sorted(by: { $0.0 < $1.0 }) where !out.contains(destination) {
            out.append(destination)
        }
        // A specific draft already opens the Drafts page.
        if out.contains(where: { if case .draft = $0 { true } else { false } }) { out.removeAll { $0 == .drafts } }
        return Array(out.prefix(maxOffers))
    }

    private static let notNames: Set<String> = ["the", "a", "an", "your", "this", "that", "new", "same", "other", "next"]

    private static func project(_ raw: String) -> ChatSuggestionDestination? {
        let name = raw.trimmingCharacters(in: CharacterSet(charactersIn: "._-"))
        guard !name.isEmpty, !notNames.contains(name) else { return nil }
        return .project(name)
    }

    /// The reply with quoted material taken out: fenced code, quote lines and quoted spans. A quoted
    /// span stays only when the reply tells the owner to type it ("Type \"check task 42\" in Chat"),
    /// which is the old way of making the owner retype a command.
    static func ownWords(_ text: String) -> String {
        var lines: [String] = []
        var fenced = false
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                fenced.toggle()
                lines.append(".")
                continue
            }
            // A quote line stands for someone else's words. It also breaks the sentence around it.
            lines.append(fenced || trimmed.hasPrefix(">") ? "." : line)
        }
        var out = lines.joined(separator: "\n")
        let directive = #"\b(type|send|say|enter|run|tap)\s*:?\s*["“`]([^"”`\n]{1,80})["”`]"#
        out = out.replacingOccurrences(of: directive, with: "$1 $2", options: [.regularExpression, .caseInsensitive])
        // Any other quoted span is someone else's text. Single quotes stay: they are apostrophes.
        out = out.replacingOccurrences(of: #"["“][^"”\n]*["”]|`[^`\n]*`"#, with: " . ",
                                       options: .regularExpression)
        return out
    }

    /// True when the clause before a match says not to do it ("You do not need to check task 42").
    private static func negated(_ before: String) -> Bool {
        let clause = before.split(whereSeparator: { ".!?;,:\n".contains($0) }).last.map(String.init) ?? before
        let words = clause.replacingOccurrences(of: "\u{2019}", with: "'")
        return words.range(of: #"\b(?:not|never|no need|without|don't|dont|do not|doesn't|didn't|won't|can't|cannot|shouldn't|no longer)\b|n't\b"#,
                           options: .regularExpression) != nil
    }

    /// Checks one destination against the phone's own reads.
    static func resolve(_ destination: ChatSuggestionDestination, in context: ChatSuggestionContext) -> ChatSuggestionState {
        func ready(_ title: String, _ detail: String, _ symbol: String) -> ChatSuggestionState {
            .ready(ChatSuggestionOffer(destination: destination, account: context.account, title: title, detail: detail, symbol: symbol))
        }
        switch destination {
        case .task(let id):
            guard let jobs = context.jobs else { return .checking }
            guard let job = jobs.first(where: { $0.id == id }) else {
                return .unavailable("Task #\(id) is not in your current tasks.")
            }
            if job.archivedAt != nil { return .unavailable("Task #\(id) is archived.") }
            if job.status == "proposed" {
                return .unavailable("Task #\(id) has not been approved, so it has no task page yet. Approval stays on its card.")
            }
            guard let look = TaskLook(jobStatus: job.status, lastEvent: job.lastEvent) else {
                return .unavailable("Task #\(id) has no page to open.")
            }
            var detail = [job.repo, look.word].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            if look.state == .ready || look.state == .finished { detail += ". Opening does not accept it" }
            return ready("Open task #\(id)", detail, "checklist")
        case .draft(let id):
            guard let drafts = context.drafts else { return .checking }
            guard let draft = drafts.first(where: { $0.id == id }) else {
                return .unavailable("Draft #\(id) is not in your drafts.")
            }
            let subject = draft.subject.isEmpty ? "(no subject)" : draft.subject
            let state = draft.review == nil ? "to review" : "reviewed"
            return ready("Open Drafts", "Draft #\(id) · \(subject) · \(state)", "envelope")
        case .drafts:
            let open = context.drafts.map { list in list.filter { $0.review == nil }.count }
            return ready("Open Drafts", open.map { $0 == 1 ? "1 draft to review" : "\($0) drafts to review" } ?? "Shadow drafts", "envelope")
        case .project(let raw):
            guard let repos = context.repos else { return .checking }
            let matches = repos.filter { $0.caseInsensitiveCompare(raw) == .orderedSame }
            guard matches.count == 1, let name = matches.first else {
                return .unavailable("Project \(raw) is not in your project list.")
            }
            return .ready(ChatSuggestionOffer(destination: .project(name), account: context.account,
                                              title: "Open project tasks", detail: name, symbol: "folder"))
        }
    }

    /// The states for a reply, in order. An unsupported recommendation is simply absent.
    static func states(for message: Assistant.Message, in context: ChatSuggestionContext) -> [ChatSuggestionState] {
        find(in: message).map { resolve($0, in: context) }
    }

    /// The destination a tap may open, or nil. The account must be the one the button was verified
    /// under, and a fresh read must still give the same target.
    static func confirm(_ offer: ChatSuggestionOffer, fresh: ChatSuggestionContext) -> ChatSuggestionDestination? {
        guard fresh.account == offer.account,
              case .ready(let again) = resolve(offer.destination, in: fresh),
              again.destination == offer.destination else { return nil }
        return offer.destination
    }
}

/// One suggestion button: the target is on the button before the tap. Only opens a page.
struct ChatSuggestionButton: View {
    let offer: ChatSuggestionOffer
    var busy = false
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: offer.symbol).foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: offer.title)
                        .font(.appSubheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(verbatim: offer.detail)
                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if busy {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.right").font(.appFootnote).foregroundStyle(Theme.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(Theme.Space.m)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .card()
        .accessibilityLabel("\(offer.title), \(offer.detail)")
        .accessibilityIdentifier(Self.identifier(offer.destination))
    }

    static func identifier(_ destination: ChatSuggestionDestination) -> String {
        switch destination {
        case .task(let id): "chat.suggestion.task.\(id)"
        case .draft(let id): "chat.suggestion.draft.\(id)"
        case .drafts: "chat.suggestion.drafts"
        case .project(let name): "chat.suggestion.project.\(name)"
        }
    }
}

// MARK: - Item 199: the job's effort, one quiet control before Approve

/// Low, Medium and High as one row of small capsules under a proposed job's task. The level the card names is
/// selected (Medium unless something set it); a level outside the three that the card already names (Extra high,
/// Max) shows as a fourth capsule, so it is visible and kept. A tap on another level calls `onPick` once; the
/// caller sends it as `JobEffortChoice.edit`. A card that cannot take a choice shows the level as one line.
/// At accessibility sizes the capsules stack, so no title is cut.
struct JobEffortControl: View {
    var card: Assistant.Card
    var busy: Bool = false
    var onPick: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var selected: String { JobEffortChoice.shown(card) }

    var body: some View {
        if JobEffortChoice.editable(card) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs))
                : AnyLayout(HStackLayout(spacing: Theme.Space.xs))
            layout {
                Text("Effort")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.trailing, Theme.Space.xs)
                ForEach(JobEffortChoice.options(for: card), id: \.self) { effort in
                    capsule(effort)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Effort")
        } else {
            Text("Effort: \(JobEffortChoice.title(selected))")
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func capsule(_ effort: String) -> some View {
        let on = effort == selected
        return Button {
            if JobEffortChoice.edit(card, to: effort) != nil { onPick(effort) }
        } label: {
            Text(JobEffortChoice.title(effort))
                .font(.appFootnote.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
                .frame(minHeight: 32)
                .padding(.horizontal, Theme.Space.s)
                .background(on ? Theme.surfaceRaised : Color.clear, in: Capsule())
                .overlay(Capsule().strokeBorder(on ? Theme.cardStroke : Theme.stroke))
                .padding(.vertical, 6)          // a 44 point target around a 32 point capsule
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(busy)
        .accessibilityLabel(JobEffortChoice.title(effort))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
