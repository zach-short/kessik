import Observation
import SwiftUI

enum ChatCardKind: String, CaseIterable, Equatable {
    case jobs, drafts, facts, health

    var verb: String { rawValue }

    var numbers: [Int] { self == .drafts ? [50] : [] }

    var title: String {
        switch self {
        case .jobs: "Active tasks"
        case .drafts: "Drafts"
        case .facts: "About me"
        case .health: "Health digest"
        }
    }

    var starter: String { self == .jobs ? "Active jobs" : title }

    var icon: String {
        switch self {
        case .jobs: "hammer"
        case .drafts: "envelope"
        case .facts: "person.text.rectangle"
        case .health: "waveform.path.ecg"
        }
    }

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

enum ChatCardDestination: Equatable {
    case page(AssistantRoute)
    case healthSheet
}

enum ChatCardData: Equatable {
    case jobs([Assistant.Job])
    case drafts([Assistant.Draft])
    case facts([Assistant.Fact])
    case health(Assistant.Health)
}

struct ChatCardRow: Equatable, Identifiable {
    enum Tone: Equatable { case good, attention, quiet }

    enum Status: Equatable {
        case job(String, lastEvent: String? = nil)
        case label(String, icon: String?, tone: Tone)
    }

    var id: String
    var tone: Tone
    var title: String
    var line: String
    var status: Status
}

struct ChatCardContent: Equatable {
    static let maxRows = 5

    var note: String
    var rows: [ChatCardRow]

    var isEmpty: Bool { rows.isEmpty }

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

@MainActor
@Observable
final class ChatCardFeed {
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

    static let freshFor: TimeInterval = 45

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

    func reload(_ kinds: [ChatCardKind], using fetch: Fetch) async {
        for kind in kinds { await load(kind, force: true, using: fetch) }
    }

    func set(_ kind: ChatCardKind, _ data: ChatCardData, checked: Date = .now) {
        entries[kind] = Entry(data: data, checked: checked)
    }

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
    var failureText: String
    var perform: () async throws -> Void
}

struct ChatCardActions {
    var primary: ChatCardAction
    var secondary: CalmAction?
    var newerMessageExists = false
    var waitsForOwner = false
    var doneLine = "Done"
    var undo: ChatCardAction?
    var undoneLine = "Undone"

    var isPassed: Bool { ChatCardRules.isPassed(newerMessageExists: newerMessageExists, waitsForOwner: waitsForOwner) }
}

enum ChatCardRules {
    static func isPassed(newerMessageExists: Bool, waitsForOwner: Bool) -> Bool {
        newerMessageExists && !waitsForOwner
    }

    static func newerMessageExists(cardMessageID: Int, topicMessageIDs: [Int]) -> Bool {
        topicMessageIDs.contains { $0 > cardMessageID }
    }
}

@MainActor
@Observable
final class ChatCardActionModel {
    enum Phase: Equatable { case idle, running, done, failed }

    private(set) var phase: Phase = .idle
    private(set) var failure: String?
    private(set) var successes = 0
    private(set) var failures = 0
    private(set) var undone = false
    private(set) var undoFailure: String?

    private var last: ChatCardAction?
    private var task: Task<Void, Never>?

    init() {}

    init(phase: Phase, failure: String? = nil) {
        self.phase = phase
        self.failure = failure
    }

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

    func retry() {
        guard phase == .failed, let last else { return }
        tap(last)
    }

    func finish() async { await task?.value }
}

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

struct ChatCardView: View {
    @Environment(\.openAgentTarget) private var openTarget
    var kind: ChatCardKind
    var feed: ChatCardFeed
    var fetch: ChatCardFeed.Fetch
    var openHealth: () -> Void = {}
    var actions: ChatCardActions?

    @State private var run = ChatCardActionModel()

    var body: some View {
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

struct ChatCardRowView: View {
    var row: ChatCardRow

    @Environment(\.dynamicTypeSize) private var typeSize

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

struct ChatStarterChips: View {
    var send: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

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

enum ChatSuggestionDestination: Hashable {
    case task(Int)
    case draft(Int)
    case drafts
    case project(String)

    var needsDrafts: Bool {
        switch self {
        case .draft, .drafts: true
        case .task, .project: false
        }
    }
}

struct ChatSuggestionContext: Equatable {
    var account: AssistantListAccount
    var jobs: [Assistant.Job]?
    var repos: [String]?
    var drafts: [Assistant.Draft]?
}

struct ChatSuggestionOffer: Hashable {
    var destination: ChatSuggestionDestination
    var account: AssistantListAccount
    var title: String
    var detail: String
    var symbol: String
}

enum ChatSuggestionState: Equatable {
    case ready(ChatSuggestionOffer)
    case checking
    case unavailable(String)
}

enum ChatSuggestion {
    static let maxOffers = 3

    static func find(in message: Assistant.Message) -> [ChatSuggestionDestination] {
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
        if out.contains(where: { if case .draft = $0 { true } else { false } }) { out.removeAll { $0 == .drafts } }
        return Array(out.prefix(maxOffers))
    }

    private static let notNames: Set<String> = ["the", "a", "an", "your", "this", "that", "new", "same", "other", "next"]

    private static func project(_ raw: String) -> ChatSuggestionDestination? {
        let name = raw.trimmingCharacters(in: CharacterSet(charactersIn: "._-"))
        guard !name.isEmpty, !notNames.contains(name) else { return nil }
        return .project(name)
    }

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
            lines.append(fenced || trimmed.hasPrefix(">") ? "." : line)
        }
        var out = lines.joined(separator: "\n")
        let directive = #"\b(type|send|say|enter|run|tap)\s*:?\s*["“`]([^"”`\n]{1,80})["”`]"#
        out = out.replacingOccurrences(of: directive, with: "$1 $2", options: [.regularExpression, .caseInsensitive])
        out = out.replacingOccurrences(of: #"["“][^"”\n]*["”]|`[^`\n]*`"#, with: " . ",
                                       options: .regularExpression)
        return out
    }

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

    static func states(for message: Assistant.Message, in context: ChatSuggestionContext) -> [ChatSuggestionState] {
        find(in: message).map { resolve($0, in: context) }
    }

    static func confirm(_ offer: ChatSuggestionOffer, fresh: ChatSuggestionContext) -> ChatSuggestionDestination? {
        guard fresh.account == offer.account,
              case .ready(let again) = resolve(offer.destination, in: fresh),
              again.destination == offer.destination else { return nil }
        return offer.destination
    }
}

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
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(busy)
        .accessibilityLabel(JobEffortChoice.title(effort))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
