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
        case .jobs: "Active jobs"
        case .drafts: "Drafts"
        case .facts: "About me"
        case .health: "Health digest"
        }
    }

    /// The starter chip text. Item 187 gives each of these a fixed reply that names this card.
    var starter: String { title }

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
        case .jobs: "No jobs are running now."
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
        case job(String)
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
            let waiting = active.filter { $0.status == "waiting" }.count
            let note = waiting > 0 ? "\(active.count) active, \(waiting) waiting for you" : "\(active.count) active"
            let rows = active.prefix(maxRows).map { job in
                ChatCardRow(id: "job-\(job.id)", tone: jobTone(job.status), title: job.repo,
                            line: job.task, status: .job(job.status))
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

    private static func jobTone(_ status: String) -> ChatCardRow.Tone {
        switch status {
        case "started": .good
        case "waiting": .attention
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

    /// Fetches one card unless a fetch of it runs now.
    func load(_ kind: ChatCardKind, using fetch: Fetch) async {
        var e = entry(kind)
        guard !e.loading else { return }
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
        for kind in kinds { await load(kind, using: fetch) }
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

/// A card under the assistant message that names it: a title, a short muted note, up to five rows
/// and a See all row that opens the full page. It has no approve, send or delete control; approvals
/// stay on the signed card flow.
struct ChatCardView: View {
    var kind: ChatCardKind
    var feed: ChatCardFeed
    var fetch: ChatCardFeed.Fetch
    /// See all for the health card, which is a sheet, not a page.
    var openHealth: () -> Void = {}

    var body: some View {
        let shown = feed.state(kind, retry: CalmAction("Try again", role: .plain) { reload() })
        let state = shown.0
        let content = shown.1
        CalmCard(header: CardHeaderRow(icon: kind.icon, title: kind.title, subtitle: note(state))) {
            switch state.kind {
            case .loading:
                ForEach(0..<3, id: \.self) { ChatCardSkeletonRow(index: $0) }
            case .ready:
                ForEach(content?.rows ?? []) { ChatCardRowView(row: $0) }
            case .empty, .offline, .error:
                CalmState(state)
            }
            if state.kind == .ready || state.kind == .empty { seeAll }
        }
        .accessibilityElement(children: .contain)
        .task { await feed.load(kind, using: fetch) }
    }

    private func note(_ state: PageState) -> String? {
        state.kind == .ready ? state.sentence : nil
    }

    private func reload() {
        Task { await feed.load(kind, using: fetch) }
    }

    @ViewBuilder
    private var seeAll: some View {
        switch kind.seeAll {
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

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            Circle()
                .fill(Self.color(row.tone))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !row.line.isEmpty {
                    Text(row.line)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch row.status {
            case .job(let status): JobStatus(status: status)
            case .label(let text, let icon, let tone): Chip(text: text, icon: icon, color: Self.chipColor(tone))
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

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible(), spacing: Theme.Space.s)],
                  spacing: Theme.Space.s) {
            ForEach(ChatCardKind.allCases, id: \.self) { kind in
                Button { send(kind.starter) } label: {
                    Label(kind.starter, systemImage: kind.icon)
                        .font(.appSubheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, Theme.Space.m)
                        .background(Theme.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.cardStroke))
                        .contentShape(Capsule())
                }
                .buttonStyle(.press)
            }
        }
    }
}
