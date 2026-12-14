import SwiftUI

/// Identity excludes incidental changes such as the last connection date.
struct AssistantListAccount: Hashable {
    let id: UUID?
    let address: String?
    let user: String

    init(_ mac: Host?, _ user: String) {
        id = mac?.id
        address = mac?.address
        self.user = user
    }
}

struct ListReadStatus: View {
    let name: String
    let loaded: Bool
    let reading: Bool
    let failure: String?
    var saved = false
    let retry: () -> Void

    @ViewBuilder var body: some View {
        if let failure {
            let title = loaded
                ? (saved ? "Review saved. " : "") + "These \(name) may be out of date."
                : "Could not load \(name)"
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Label(title, systemImage: "exclamationmark.triangle")
                    .font(.appHeadline)
                    .foregroundStyle(Theme.warning)
                Text(verbatim: failure)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                Button("Try again", action: retry)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(reading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
            .card()
        } else if !loaded {
            SkeletonRows()
        } else if reading {
            Notice("Updating \(name)...", icon: "arrow.clockwise", tone: .info)
        }
    }
}

struct AssistantListEmpty: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            Image(systemName: symbol)
                .font(.largeTitle)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(title).font(.appHeadline).foregroundStyle(Theme.textPrimary)
            Text(message).font(.appSubheadline).foregroundStyle(Theme.textSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity)
        .card()
    }
}
