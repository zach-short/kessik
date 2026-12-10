import SwiftUI

/// A job in the chat, as job card 4 of the calm design: the repo icon and the task on top, a
/// three-part bar (start, work, end), then one status line. Color sits in the marks only: the repo
/// icon carries the repo color, the status mark and the current bar part carry the status color.
/// A job that waits for you gets a thin amber outline and one Answer button. A proposed job shows
/// the exact text Claude gets and starts nothing until Approve.
struct HandoffCardView: View {
    var card: Assistant.Card
    var busy: Bool
    var onApprove: () -> Void
    var onEdit: () -> Void
    var onReject: () -> Void
    var onOpen: () -> Void

    private var look: JobLook { JobLook(status: card.status) }
    private var repo: RepoLook { RepoLook(repo: card.repo) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: repo.symbol)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(repo.color)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(card.task)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(look.stage == .needsOK ? nil : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if look.stage != .needsOK && look.stage != .declined {
                HStack(spacing: 4) {
                    ForEach(0..<JobLook.parts, id: \.self) { i in
                        Capsule()
                            .fill(look.partColor(i))
                            .frame(height: 3)
                    }
                }
                .accessibilityHidden(true)
            }

            HStack(spacing: 6) {
                Image(systemName: look.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(look.color)
                    .accessibilityHidden(true)
                (Text(look.word)
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(look.stage == .waiting ? look.color : Theme.textPrimary)
                 + Text(" in \(card.repo)")
                    .font(.appCaption)
                    .foregroundStyle(Theme.textSecondary))
            }
            .accessibilityElement(children: .combine)

            ForEach(card.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.shield")
                    .font(.appCaption)
                    .foregroundStyle(Theme.warning)
            }

            actions
        }
        .padding(Theme.Space.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if look.stage == .waiting {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(look.color.opacity(0.45), lineWidth: 1)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch look.stage {
        case .needsOK:
            VStack(alignment: .leading, spacing: 0) {
                Button(action: onApprove) {
                    if busy { ProgressView() } else { Text("Approve and start") }
                }
                .buttonStyle(JobPillButtonStyle())
                .disabled(busy)
                HStack(spacing: Theme.Space.l) {
                    Button("Edit", action: onEdit).buttonStyle(JobLinkButtonStyle())
                    Button("Not now", action: onReject).buttonStyle(JobLinkButtonStyle())
                }
                .disabled(busy)
            }
        case .waiting:
            Button("Answer", action: onOpen).buttonStyle(JobPillButtonStyle())
        case .declined:
            EmptyView()
        default:
            Button("Open terminal", action: onOpen).buttonStyle(JobLinkButtonStyle())
        }
    }
}

/// The state of a job as the card draws it. The Mac sends only the status word today, so the bar has
/// three parts the app can know: start, work and end. Steps, commits and the gate come later (row 107).
struct JobLook: Equatable {
    enum Stage: Equatable { case needsOK, starting, working, waiting, done, failed, declined }

    static let parts = 3
    static let working = Color(red: 0x7F / 255, green: 0xB2 / 255, blue: 0xE5 / 255)
    static let waits = Color(red: 0xE5 / 255, green: 0xB5 / 255, blue: 0x67 / 255)
    static let doneGreen = Color(red: 0x7C / 255, green: 0xC9 / 255, blue: 0xA0 / 255)
    static let failedRed = Color(red: 0xE5 / 255, green: 0x80 / 255, blue: 0x7D / 255)
    static let passed = Color(white: 0x6E / 255)
    static let track = Color(white: 0x2E / 255)

    var stage: Stage

    init(status: String) {
        switch status {
        case "proposed": stage = .needsOK
        case "approved": stage = .starting
        case "started": stage = .working
        case "waiting": stage = .waiting
        case "finished": stage = .done
        case "failed": stage = .failed
        case "rejected": stage = .declined
        default: stage = .needsOK
        }
    }

    var word: String {
        switch stage {
        case .needsOK: "Needs your OK"
        case .starting: "Starting"
        case .working: "Working"
        case .waiting: "Waits for you"
        case .done: "Done"
        case .failed: "Did not start"
        case .declined: "Declined"
        }
    }

    var symbol: String {
        switch stage {
        case .needsOK: "checkmark.seal"
        case .starting: "clock"
        case .working: "circle.dotted"
        case .waiting: "exclamationmark.circle"
        case .done: "checkmark.circle"
        case .failed: "xmark.circle"
        case .declined: "minus.circle"
        }
    }

    var color: Color {
        switch stage {
        case .needsOK, .declined: Theme.textSecondary
        case .starting, .working: Self.working
        case .waiting: Self.waits
        case .done: Self.doneGreen
        case .failed: Self.failedRed
        }
    }

    /// The part of the bar the job is in now, or nil when it has ended well (all parts grey).
    var current: Int? {
        switch stage {
        case .starting, .failed: 0
        case .working, .waiting: 1
        case .done, .needsOK, .declined: nil
        }
    }

    func partColor(_ i: Int) -> Color {
        if stage == .done { return Self.passed }
        guard let current else { return Self.track }
        if i < current { return Self.passed }
        return i == current ? color : Self.track
    }
}

/// A repo's icon and color. The same name always gets the same look, so a repo is known at a glance.
struct RepoLook: Equatable {
    static let palette: [Color] = [
        Color(red: 0xD9 / 255, green: 0x91 / 255, blue: 0x6F / 255),
        Color(red: 0xA7 / 255, green: 0x96 / 255, blue: 0xD6 / 255),
        Color(red: 0xD4 / 255, green: 0x8F / 255, blue: 0xB0 / 255),
        Color(red: 0x8F / 255, green: 0xBF / 255, blue: 0xD9 / 255),
        Color(red: 0xC9 / 255, green: 0xB9 / 255, blue: 0x7A / 255),
    ]

    var symbol: String
    var color: Color

    init(repo: String) {
        let name = repo.lowercased()
        if name.contains("server") || name.contains("home") {
            symbol = "server.rack"
        } else if name.contains("sandbox") || name.contains("test") {
            symbol = "flask"
        } else if name.contains("kessik") || name.contains("app") || name.contains("ios") {
            symbol = "iphone"
        } else {
            symbol = "folder"
        }
        // A stable hash: Swift's own hashValue changes between launches.
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        color = Self.palette[sum % Self.palette.count]
    }
}

/// The one filled button on a job card: a light pill with dark text, 36 pt tall inside a 44 pt target.
struct JobPillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appSubheadline.weight(.semibold))
            .foregroundStyle(Theme.background)
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 36)
            .background(isEnabled ? Theme.textPrimary : Theme.textTertiary, in: Capsule())
            .frame(minHeight: 44)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

/// Every other action on a job card: plain text, 44 pt tall.
struct JobLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appSubheadline.weight(.semibold))
            .foregroundStyle(Theme.textPrimary)
            .frame(minHeight: 44)
            .opacity(configuration.isPressed ? 0.5 : 1)
            .contentShape(Rectangle())
    }
}

/// Edit a card's task and tier before approving it.
struct CardEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    var card: Assistant.Card
    var onApprove: (_ task: String, _ tier: String) -> Void
    @State private var task: String
    @State private var tier: String

    init(card: Assistant.Card, onApprove: @escaping (_ task: String, _ tier: String) -> Void) {
        self.card = card
        self.onApprove = onApprove
        _task = State(initialValue: card.task)
        _tier = State(initialValue: card.tier)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $task)
                        .frame(minHeight: 160)
                } header: {
                    Text("Task for Claude")
                } footer: {
                    Text("Claude gets this text and nothing else. Keep it to the coding work.")
                }
                Section("Model") {
                    Picker("Tier", selection: $tier) {
                        ForEach(Assistant.tiers, id: \.name) { t in
                            VStack(alignment: .leading) {
                                Text("\(t.name) · \(t.model)")
                                Text(t.note).font(.appCaption).foregroundStyle(Theme.textSecondary)
                            }
                            .tag(t.name)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    LabeledContent("Repo", value: card.repo)
                }
            }
            .navigationTitle("Edit job \(card.id)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Approve") { onApprove(task, tier) }
                        .disabled(task.trimmingCharacters(in: .whitespacesAndNewlines).count < 8)
                }
            }
        }
    }
}
