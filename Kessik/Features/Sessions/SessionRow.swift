import SwiftUI

struct SessionJob: Hashable {
    var title: String
    var readyForReview: Bool
}

protocol SessionJobProviding {
    func job(forSession name: String, path: String, mac: String) -> SessionJob?
}

private struct SessionJobsKey: EnvironmentKey {
    static let defaultValue: (any SessionJobProviding)? = nil
}

extension EnvironmentValues {
    var sessionJobs: (any SessionJobProviding)? {
        get { self[SessionJobsKey.self] }
        set { self[SessionJobsKey.self] = newValue }
    }
}

struct SessionEntry: Identifiable, Hashable {
    var macID: UUID
    var macName: String
    var session: TmuxSession
    var job: SessionJob?
    var starting = false
    var stored = false

    var id: String { "\(macID.uuidString)/\(session.id)" }
    var state: SessionState { session.status.state }
    var title: String { job?.title ?? session.name }
    var readyForReview: Bool { job?.readyForReview ?? false }
}

struct EarlierEntry: Identifiable, Hashable {
    enum Kind: Hashable {
        case archived(ArchivedSession)
        case unreachable(TmuxSession)
    }

    var macID: UUID
    var macName: String
    var kind: Kind

    var id: String {
        switch kind {
        case .archived(let session): "archived/\(macID.uuidString)/\(session.id)"
        case .unreachable(let session): "away/\(macID.uuidString)/\(session.id)"
        }
    }

    var title: String {
        switch kind {
        case .archived(let session): session.name
        case .unreachable(let session): session.name
        }
    }
}

enum SessionAge {
    static func text(_ date: Date, now: Date = .now) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return "just now"
        case ..<3600: return "\(seconds / 60) min ago"
        case ..<86_400: return "\(seconds / 3600) h ago"
        default: return "\(seconds / 86_400) d ago"
        }
    }
}

enum SessionLine {
    static func text(for entry: SessionEntry, now: Date = .now) -> String {
        let session = entry.session
        if entry.starting { return "Starting · \(entry.macName)" }
        if entry.stored { return "\(storedWord(entry.state)) · \(entry.macName)" }
        let changed = session.status.changed
        let lead: String
        switch entry.state {
        case .needsInput:
            lead = changed.map { "Asked \(SessionAge.text($0, now: now))" } ?? "Waiting for you"
        case .working:
            lead = changed.map { "Working since \(SessionAge.text($0, now: now))" } ?? "Working"
        case .yourTurn:
            lead = changed.map { "Stopped \(SessionAge.text($0, now: now))" } ?? "Started \(SessionAge.text(session.created, now: now))"
        case .shell:
            lead = "Shell, started \(SessionAge.text(session.created, now: now))"
        case .unknown:
            lead = "Started \(SessionAge.text(session.created, now: now))"
        }
        return "\(lead) · \(entry.macName)"
    }

    private static func storedWord(_ state: SessionState) -> String {
        switch state {
        case .needsInput: "Needs input"
        case .working: "Working"
        case .yourTurn, .unknown: "Your turn"
        case .shell: "Shell"
        }
    }

    static func text(for entry: EarlierEntry, now: Date = .now) -> String {
        switch entry.kind {
        case .archived(let session):
            "Archived \(SessionAge.text(session.date, now: now)) · \(entry.macName)"
        case .unreachable:
            "Mac not reachable · \(entry.macName)"
        }
    }
}

private struct SessionRowBody<Icon: View>: View {
    var title: String
    var line: String
    var monoTitle: Bool
    var badge: String?
    var dimmed = false
    @ViewBuilder var icon: () -> Icon
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        layout {
            icon()
                .frame(width: 40, height: 40)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(monoTitle ? MonoFont.current.font(.body).weight(.semibold) : .appHeadline)
                    .foregroundStyle(dimmed ? Theme.textSecondary : Theme.textPrimary)
                    .lineLimit(stacked ? nil : 2)
                    .fixedSize(horizontal: false, vertical: stacked)
                Text(line)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(stacked ? nil : 1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: stacked)
                if let badge {
                    Text(badge)
                        .font(.appCaption.weight(.semibold))
                        .foregroundStyle(Theme.online)
                        .padding(.horizontal, Theme.Space.s)
                        .padding(.vertical, 2)
                        .background(Theme.online.opacity(0.15), in: Capsule())
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct SessionRow: View {
    var entry: SessionEntry
    var onAttach: () -> Void = {}
    var onArchive: (() -> Void)?
    var loadPreview: (() async -> String?)?

    var body: some View {
        if entry.starting || entry.stored {
            content
        } else {
            content
                .contextMenu {
                    Button("Open", systemImage: "arrow.right.circle", action: onAttach)
                    if let onArchive {
                        Button("Archive", systemImage: "archivebox", role: .destructive, action: onArchive)
                    }
                } preview: {
                    SessionPreview(entry: entry, load: loadPreview)
                }
        }
    }

    private var content: some View {
        SessionRowBody(title: entry.title, line: SessionLine.text(for: entry),
                       monoTitle: entry.job == nil,
                       badge: entry.state == .yourTurn && entry.readyForReview ? "Ready for review" : nil) {
            if entry.starting {
                ProgressView().controlSize(.small).tint(Theme.accent)
            } else {
                switch entry.state {
                case .working:
                    WorkingSymbol()
                case .needsInput:
                    Image(systemName: "questionmark.bubble.fill").font(.appBody.weight(.semibold)).foregroundStyle(Theme.warning)
                case .yourTurn, .unknown:
                    Image(systemName: entry.readyForReview ? "checkmark.circle.fill" : "sparkles")
                        .font(.appBody.weight(.semibold))
                        .foregroundStyle(entry.readyForReview ? Theme.online : Theme.textSecondary)
                case .shell:
                    Image(systemName: "terminal").font(.appBody.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }
}

struct WorkingSymbol: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let symbol = Image(systemName: "arrow.triangle.2.circlepath")
            .font(.appBody.weight(.semibold))
            .foregroundStyle(Theme.accent)
        if reduceMotion {
            symbol
        } else if #available(iOS 18.0, *) {
            symbol.symbolEffect(.rotate, options: .repeat(.continuous))
        } else {
            ProgressView().controlSize(.small).tint(Theme.accent)
        }
    }
}

struct SessionPreview: View {
    var entry: SessionEntry
    var load: (() async -> String?)?
    @State private var screen: String?
    @State private var reading = true

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(entry.title)
                .font(MonoFont.current.font(.body).weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(SessionLine.text(for: entry))
                .font(.appSubheadline)
                .foregroundStyle(Theme.textSecondary)
            Divider()
            if let screen, !screen.isEmpty {
                Text(verbatim: screen)
                    .font(MonoFont.current.font(.caption))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(14)
            } else if reading, load != nil {
                ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Text(verbatim: entry.session.path)
                    .font(MonoFont.current.font(.caption))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
        }
        .padding(Theme.Space.l)
        .frame(width: 320, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.background)
        .task {
            guard let load else { reading = false; return }
            screen = await load()
            reading = false
        }
    }
}

struct EarlierRow: View {
    var entry: EarlierEntry

    var body: some View {
        SessionRowBody(title: entry.title, line: SessionLine.text(for: entry), monoTitle: true, badge: nil, dimmed: true) {
            switch entry.kind {
            case .archived:
                Image(systemName: "archivebox").font(.appBody.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            case .unreachable:
                Image(systemName: "wifi.slash").font(.appBody.weight(.semibold)).foregroundStyle(Theme.textTertiary)
            }
        }
    }
}
