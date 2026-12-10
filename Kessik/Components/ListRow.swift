import SwiftUI

/// The one list row: an icon well, a title, one secondary line and a trailing slot. Put rows in a
/// `CalmCard`, which draws the hairlines between them.
struct ListRow<Trailing: View>: View {
    var icon: String?
    var iconTint: Color = Theme.textSecondary
    var title: String
    var subtitle: String?
    /// Code and command text uses the mono font. A row never shows a hostname or an IP address
    /// (those live in Edit Mac only), so a row that shows an address does not set this.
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

    @Environment(\.dynamicTypeSize) private var typeSize

    /// At accessibility sizes the row stacks: the icon goes above the text, and the title and the
    /// subtitle wrap in full, so no label clips. At other sizes the subtitle keeps one line.
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            let layout = stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
                : AnyLayout(HStackLayout(spacing: Theme.Space.m))
            layout {
                if let icon {
                    if stacked {
                        Image(systemName: icon)
                            .font(.appBody.weight(.semibold))
                            .foregroundStyle(iconTint)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: icon)
                            .font(.appBody.weight(.semibold))
                            .foregroundStyle(iconTint)
                            .frame(width: 40, height: 40)
                            .background(Theme.surfaceRaised,
                                        in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                            .accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(monoTitle ? MonoFont.current.font(.body).weight(.semibold) : .appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(stacked ? nil : 2)
                        .fixedSize(horizontal: false, vertical: stacked)
                    if let subtitle {
                        Text(subtitle)
                            .font(monoSubtitle ? Theme.mono : .appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(stacked ? nil : 1)
                            .truncationMode(.middle)
                            .fixedSize(horizontal: false, vertical: stacked)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, Theme.Space.s)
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
