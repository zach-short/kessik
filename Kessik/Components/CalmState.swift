import SwiftUI

/// The body of a page that has no content to show: one calm sentence and at most one button,
/// with no icon column. Loading shows a small spinner above the sentence. A `.ready` state draws
/// nothing, because the page shows its content then.
struct CalmState: View {
    var state: PageState

    init(_ state: PageState) { self.state = state }

    var body: some View {
        if state.kind != .ready {
            VStack(spacing: Theme.Space.m) {
                if state.kind == .loading {
                    ProgressView()
                        .tint(Theme.textSecondary)
                        .accessibilityHidden(true)
                }
                Text(verbatim: state.sentence)
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let action = state.action {
                    CalmActionButton(action)
                        .padding(.top, Theme.Space.xs)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.xl)
        }
    }
}

#Preview {
    VStack {
        CalmState(.loading("Connecting to Mac..."))
        CalmState(.empty("No jobs yet. Ask the assistant for code work and approve the card.", nil))
        CalmState(.error("Mac did not answer. It can be asleep or off the network.",
                         CalmAction("Try again") {}))
    }
    .background(Theme.background)
}
