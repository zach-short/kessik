import SwiftUI

/// The label over a group of cards or rows.
struct SectionLabel: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.appFootnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, Theme.Space.xs)
            .accessibilityAddTraits(.isHeader)
    }
}
