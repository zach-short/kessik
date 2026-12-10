import SwiftUI

/// The small caps label over a group of cards or rows.
struct SectionLabel: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.appCaption.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(Theme.textTertiary)
            .padding(.top, Theme.Space.xs)
            .accessibilityAddTraits(.isHeader)
    }
}
