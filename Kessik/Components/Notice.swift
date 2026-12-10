import SwiftUI

/// The one notice: an icon, a message and an optional action. Use it for errors, warnings and
/// hints in every tab, in place of a hand-built label in a card.
struct Notice: View {
    enum Tone { case info, warning, error }

    var icon: String
    var text: String
    var tone: Tone = .warning
    var actionTitle: String?
    var action: (() -> Void)?

    init(_ text: String, icon: String, tone: Tone = .warning,
         actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.text = text
        self.icon = icon
        self.tone = tone
        self.actionTitle = actionTitle
        self.action = action
    }

    private var color: Color {
        switch tone {
        case .info: Theme.textSecondary
        case .warning: Theme.warning
        case .error: Theme.accent
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Label {
                Text(LocalizedStringKey(text))
                    .foregroundStyle(tone == .info ? Theme.textSecondary : Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: icon).foregroundStyle(color)
            }
            .font(.appSubheadline)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .card()
    }
}
