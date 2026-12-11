import SwiftUI

/// A small rounded label, such as a repo name or a model tier. Long text is cut in the middle.
struct Chip: View {
    var text: String
    var icon: String?
    var color: Color = Theme.textSecondary

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            if let icon { Image(systemName: icon).font(.appCaption2.weight(.semibold)) }
            Text(text)
                .font(.appCaption.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(color)
        .padding(.horizontal, Theme.Space.s)
        .padding(.vertical, Theme.Space.xs)
        .background(color.opacity(0.12), in: Capsule())
    }
}

/// Chips side by side when they fit, else one under the other.
struct ChipRow<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.s) { content() }
            VStack(alignment: .leading, spacing: Theme.Space.xs) { content() }
        }
    }
}

/// A state word for a job, with its color.
struct JobStatus: View {
    var status: String
    /// The job's last event: a waiting job whose turn finished (`stop`) is "Your turn".
    var lastEvent: String? = nil

    var body: some View {
        if status == "waiting", JobLook.finishedTurn(lastEvent) {
            Chip(text: "Your turn", icon: "text.bubble", color: Theme.textSecondary)
        } else {
            chip
        }
    }

    @ViewBuilder
    private var chip: some View {
        switch status {
        case "approved": Chip(text: "Starting", icon: "clock", color: Theme.textSecondary)
        case "started": Chip(text: "Working", icon: "bolt.fill", color: JobLook.working)
        case "waiting": Chip(text: "Needs you", icon: "hand.raised.fill", color: Theme.warning)
        case "finished": Chip(text: "Done", icon: "checkmark", color: Theme.textSecondary)
        case "failed": Chip(text: "Could not start", icon: "exclamationmark.triangle.fill", color: Theme.danger)
        case "rejected": Chip(text: "Declined", icon: "xmark", color: Theme.textTertiary)
        default: Chip(text: "Ready to start", icon: "checkmark.seal", color: Theme.warning)
        }
    }
}

/// Request errors on the Assistant screens use the shared notice.
extension Notice {
    static func failure(_ text: String) -> Notice {
        Notice(text, icon: "exclamationmark.triangle", tone: .warning)
    }
}
