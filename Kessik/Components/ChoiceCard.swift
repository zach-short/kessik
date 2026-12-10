import SwiftUI

/// One choice of a few, drawn as a card: an optional icon, a title, a muted subtitle and a ring
/// that fills when the choice is selected. The one choice component for the tier picker,
/// question choices and the repository pick. At accessibility sizes the icon moves above the
/// text.
struct ChoiceCard: View {
    var title: String
    var subtitle: String?
    var icon: String?
    var selected: Bool
    var action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, subtitle: String? = nil, icon: String? = nil, selected: Bool,
         action: @escaping () -> Void) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.selected = selected
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                layout {
                    if let icon {
                        Image(systemName: icon)
                            .font(.appBody.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.appHeadline)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let subtitle {
                            Text(subtitle)
                                .font(.appSubheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.appTitle3)
                    .foregroundStyle(selected ? Theme.textPrimary : Theme.textQuaternary)
                    .accessibilityHidden(true)
            }
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background {
                shape.fill(Theme.surface)
                if selected { shape.fill(Theme.surfaceRaised) }
            }
            .overlay(shape.strokeBorder(selected ? Theme.textSecondary : Theme.stroke,
                                        lineWidth: selected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview {
    VStack(spacing: Theme.Space.m) {
        ChoiceCard(title: "Quick", subtitle: "A small fix in one file", icon: "hare", selected: true) {}
        ChoiceCard(title: "Careful", subtitle: "A change that needs a plan", icon: "tortoise",
                   selected: false) {}
    }
    .padding(Theme.Space.l)
    .background(Theme.background)
}
