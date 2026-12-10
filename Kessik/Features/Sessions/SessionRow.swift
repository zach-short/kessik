import SwiftUI

// The rows of the Sessions sheet (design 5.6 of docs/design/duet-gap-2026-12-10.md). A row names its
// Mac by the short name the person gave it, never by an address. This file compiles in both
// editions: the job title and the "Ready for review" badge come in through `SessionJobProviding`,
// which Kessik Home fills and the public edition leaves empty.

/// What the bridge knows about the job that runs in one session. Filled by Kessik Home only.
struct SessionJob: Hashable {
    /// The repo and the task line of the job.
    var title: String
    /// The job ended with a passing gate and commits.
    var readyForReview: Bool
}

/// Looks up the job that runs in a tmux session. The public edition has none. Nothing fills this
/// in yet: a later Home-only change reads the bridge jobs and sets it in the environment.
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

/// One live tmux session on one saved Mac. The id holds the Mac and the session name, not the
/// status, so a state change keeps the row.
struct SessionEntry: Identifiable, Hashable {
    var macID: UUID
    var macName: String
    var session: TmuxSession
    var job: SessionJob?

    var id: String { "\(macID.uuidString)/\(session.id)" }
    var state: SessionState { session.status.state }
    var title: String { job?.title ?? session.name }
    var readyForReview: Bool { job?.readyForReview ?? false }
}

/// A row of Earlier: an archived session, or a session on a Mac that does not answer now.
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

/// How long ago, in the short form the rows use: "just now", "7 min ago", "2 h ago", "3 d ago".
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

/// The muted line under a row's title: what it did and when, then the Mac.
enum SessionLine {
    static func text(for entry: SessionEntry, now: Date = .now) -> String {
        let session = entry.session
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

    static func text(for entry: EarlierEntry, now: Date = .now) -> String {
        switch entry.kind {
        case .archived(let session):
            "Archived \(SessionAge.text(session.date, now: now)) · \(entry.macName)"
        case .unreachable:
            "Mac not reachable · \(entry.macName)"
        }
    }
}

/// The shared look of a row: a 40 pt icon well, the title and one muted line. At accessibility
/// sizes the well moves above the text, as `ListRow` does, so no label clips.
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

/// One live tmux session, a row of a state group. A tap opens it; the menu archives it where the
/// Mac is the active one. The title is the session name (mono) or the job's title.
struct SessionRow: View {
    var entry: SessionEntry
    var onAttach: () -> Void = {}
    /// Nil on a Mac that is not the active one: archive runs over the active link only.
    var onArchive: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SessionRowBody(title: entry.title, line: SessionLine.text(for: entry),
                       monoTitle: entry.job == nil,
                       badge: entry.state == .yourTurn && entry.readyForReview ? "Ready for review" : nil) {
            switch entry.state {
            case .working:
                if reduceMotion {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.appBody.weight(.semibold)).foregroundStyle(Theme.accent)
                } else {
                    ProgressView().controlSize(.small).tint(Theme.accent)
                }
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
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .contextMenu {
            Button("Attach", systemImage: "arrow.right.circle", action: onAttach)
            if let onArchive {
                Button("Archive", systemImage: "archivebox", role: .destructive, action: onArchive)
            }
        }
        .accessibilityAddTraits(.isButton)
    }
}

/// A row of Earlier. An archived session restores on a tap. A session on a Mac that does not
/// answer is muted and does nothing.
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
