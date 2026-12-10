import SwiftUI

/// Exact text set apart in an inset block, such as the task a job gets. It wraps at every size
/// and can be selected. `mono` is for text that is code or a command, never for an address.
struct InsetQuote: View {
    var text: String
    var mono = false

    init(text: String, mono: Bool = false) {
        self.text = text
        self.mono = mono
    }

    var body: some View {
        Text(verbatim: text)
            .font(mono ? MonoFont.current.font(.subheadline) : .appSubheadline)
            .foregroundStyle(Theme.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 3 + Theme.Space.m)
            .background(alignment: .leading) {
                Capsule()
                    .fill(Theme.stroke)
                    .frame(width: 3)
                    .accessibilityHidden(true)
            }
            .padding(Theme.Space.m)
        .background(Theme.surfaceRaised,
                    in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
    }
}

#Preview {
    VStack {
        InsetQuote(text: "Add a dark mode switch to the settings page and keep the tests green.")
        InsetQuote(text: "make test", mono: true)
    }
    .padding(Theme.Space.l)
    .background(Theme.background)
}
