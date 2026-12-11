import SwiftUI

// Item 105 (design 2.4): the place card. A reply that proposes an app place carries only its id
// and parameters; the icon, title and path come from the phone's own registry, never from the
// model. One button, Open. A card that is passed keeps its button. An id the registry does not
// know, an entry that is not available or not of class `open`, or a bad parameter draws nothing,
// and the reply text shows alone.

/// One place card, as plain values so it tests without the app.
struct AppCard: Equatable {
    var entry: AgentSurfaceEntry
    var target: AgentTarget
    /// The path line: the entry's path, with the job's number for a job's terminal.
    var path: String
    /// The model's one-line reason, at most 120 characters. The mini keeps it only in a clean topic.
    var reason: String?

    /// The card for a proposal, or nil when the phone draws none.
    static func make(_ proposal: Assistant.SurfaceProposal, remote: Bool) -> AppCard? {
        let entries = AgentSurface.entries(remote: remote)
        guard let target = AgentRouter.resolve(id: proposal.id, params: proposal.params, in: entries),
              let entry = entries.first(where: { $0.id == proposal.id }) else { return nil }
        var path = entry.path
        if case .job(let job) = target { path = "Work > Job \(job) > Terminal" }
        return AppCard(entry: entry, target: target, path: path, reason: proposal.reason)
    }
}

struct AppCardView: View {
    var card: AppCard
    /// Opens a job's activity sheet; the chat holds that sheet. Throws when the job is not found.
    var openJob: (Int) async throws -> Void

    @Environment(\.openAgentTarget) private var openTarget
    @State private var busy = false
    @State private var failure: String?

    /// A place with a short list shows that list as the chat card of item 187, with its See all,
    /// in place of a bare Open card (the owner's direction for item 105). The proposal must pass
    /// the router first, as every card does: a wrong parameter draws nothing.
    static func listKind(for proposal: Assistant.SurfaceProposal,
                         remote: Bool = UserDefaults.standard.bool(forKey: SettingsKey.remoteEnabled)) -> ChatCardKind? {
        guard AgentRouter.resolve(id: proposal.id, params: proposal.params, remote: remote) != nil else { return nil }
        return listKind(for: proposal.id)
    }

    static func listKind(for id: String) -> ChatCardKind? {
        switch id {
        case "work": .jobs
        case "drafts": .drafts
        case "about-me": .facts
        case "health": .health
        default: nil
        }
    }

    var body: some View {
        CalmCard(header: CardHeaderRow(icon: card.entry.symbol, title: card.entry.title, subtitle: card.path)) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if let reason = card.reason {
                    Text(verbatim: reason)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(action: open) {
                    ZStack {
                        Text("Open").opacity(busy ? 0 : 1)
                        if busy { ProgressView().tint(.white) }
                    }
                }
                .buttonStyle(.calmPrimary)
                .disabled(busy)
                .accessibilityLabel("Open \(card.entry.title)")
                if let failure {
                    Text(failure)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
        }
        .accessibilityElement(children: .contain)
    }

    private func open() {
        failure = nil
        if case .job(let job) = card.target {
            busy = true
            Task {
                do {
                    try await openJob(job)
                } catch {
                    failure = "Could not find job \(job). Pull down to try again."
                }
                busy = false
            }
            return
        }
        openTarget(card.target)
    }
}

#Preview {
    VStack(spacing: Theme.Space.l) {
        if let card = AppCard.make(.init(id: "settings.appearance", reason: "Theme is on this page"), remote: false) {
            AppCardView(card: card) { _ in }
        }
        if let card = AppCard.make(.init(id: "chat.deleted"), remote: false) {
            AppCardView(card: card) { _ in }
        }
    }
    .padding()
    .background(Theme.background)
    .preferredColorScheme(.dark)
}
