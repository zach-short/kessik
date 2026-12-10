import SwiftUI

/// The row that opens a card: an icon, a title, a muted subtitle and an optional chevron. With an
/// `action`, the whole row is one button. It takes the place of a `SectionLabel` above a card.
/// At accessibility sizes the icon moves above the text, so the text gets the full width.
struct CardHeaderRow: View {
    var icon: String?
    var title: String
    var subtitle: String?
    var chevron = false
    var action: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize

    init(icon: String? = nil, title: String, subtitle: String? = nil, chevron: Bool = false,
         action: (() -> Void)? = nil) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.chevron = chevron
        self.action = action
    }

    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        return HStack(spacing: Theme.Space.m) {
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
            .frame(maxWidth: .infinity, alignment: .leading)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.textQuaternary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A hairline between rows of a card, inset to the card padding.
struct Hairline: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(height: 1 / displayScale)
            .padding(.leading, Theme.Space.l)
            .accessibilityHidden(true)
    }
}

/// The calm card: an optional header row, then rows with a hairline between each pair. Give the
/// rows as plain views (`ListRow`s, a `ForEach`); the card draws the hairlines, so a page never
/// adds its own `Divider()`.
struct CalmCard<Header: View, Rows: View>: View {
    var header: Header
    @ViewBuilder var rows: () -> Rows

    init(header: Header, @ViewBuilder rows: @escaping () -> Rows) {
        self.header = header
        self.rows = rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if Header.self != EmptyView.self {
                header
                Hairline()
            }
            HairlineStack(content: rows())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

extension CalmCard where Header == EmptyView {
    init(@ViewBuilder rows: @escaping () -> Rows) {
        self.init(header: EmptyView(), rows: rows)
    }
}

/// Lays out its child views in a column with a `Hairline` between each pair.
private struct HairlineStack<Content: View>: View {
    var content: Content

    var body: some View {
        if #available(iOS 18.0, *) {
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content) { subviews in
                    ForEach(subviews.indices, id: \.self) { index in
                        if index > 0 { Hairline() }
                        subviews[index]
                    }
                }
            }
        } else {
            _VariadicView.Tree(HairlineRoot()) { content }
        }
    }
}

/// The iOS 17 path of `HairlineStack`.
private struct HairlineRoot: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(children) { child in
                if child.id != children.first?.id { Hairline() }
                child
            }
        }
    }
}

#Preview {
    ScrollView {
        CalmCard(header: CardHeaderRow(icon: "hammer", title: "Now", subtitle: "2 jobs run",
                                       chevron: true) {}) {
            ListRow("Job in app", subtitle: "Works on the task")
            ListRow("Job in site", subtitle: "Waits for you")
        }
        .padding(Theme.Space.l)
    }
    .background(Theme.background)
}
