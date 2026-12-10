import SwiftUI

/// The one list row: an icon well, a title, one secondary line and a trailing slot. Put rows in a
/// `VStack(spacing: 0)` with `Divider()` between them inside one `.card()`, or one row per card.
struct ListRow<Trailing: View>: View {
    var icon: String?
    var iconTint: Color = Theme.textSecondary
    var title: String
    var subtitle: String?
    /// Text that comes from the Mac (hostnames, paths, session names) uses the mono font.
    var monoSubtitle = false
    /// For a title that is a name on the Mac, such as a tmux session.
    var monoTitle = false
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, subtitle: String? = nil, icon: String? = nil,
         iconTint: Color = Theme.textSecondary, monoSubtitle: Bool = false, monoTitle: Bool = false,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.monoTitle = monoTitle
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.iconTint = iconTint
        self.monoSubtitle = monoSubtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            if let icon {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(iconTint)
                    .frame(width: 40, height: 40)
                    .background(Theme.surfaceRaised,
                                in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(monoTitle ? MonoFont.current.font(.body).weight(.semibold) : .headline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                if let subtitle {
                    Text(subtitle)
                        .font(monoSubtitle ? Theme.mono : .subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: Theme.Space.s)
            trailing()
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

extension ListRow where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, icon: String? = nil,
         iconTint: Color = Theme.textSecondary, monoSubtitle: Bool = false, monoTitle: Bool = false) {
        self.init(title, subtitle: subtitle, icon: icon, iconTint: iconTint,
                  monoSubtitle: monoSubtitle, monoTitle: monoTitle) { EmptyView() }
    }
}
