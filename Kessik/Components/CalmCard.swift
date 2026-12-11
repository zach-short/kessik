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

// MARK: - Settings rows

/// A settings page: a scrolling column of `SectionLabel`s over `CalmCard`s and footnotes, on the
/// calm background, with the title in the navigation bar. It takes the place of a `Form`.
struct CalmPage<Content: View>: View {
    var title: String?
    var inline = true
    @ViewBuilder var content: Content

    init(_ title: String? = nil, inline: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.inline = inline
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
        }
        .background(Theme.background)
        .modifier(PageTitle(title: title, inline: inline))
    }
}

private struct PageTitle: ViewModifier {
    var title: String?
    var inline: Bool

    func body(content: Content) -> some View {
        if let title {
            content.navigationTitle(title).navigationBarTitleDisplayMode(inline ? .inline : .large)
        } else {
            content
        }
    }
}

/// The footnote under a card, where a form section had a footer.
struct CalmFootnote: View {
    var text: Text
    init(_ text: String) { self.text = Text(text) }
    init(markdown: String) { self.text = Text(LocalizedStringKey(markdown)) }

    var body: some View {
        text
            .font(.appFootnote)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.Space.xs)
    }
}

/// One row of a settings card around any control (a toggle, a picker, a stepper, a button): the
/// card padding and a 44 pt touch target. A system control keeps its own look inside it.
struct CalmRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .font(.appBody)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Theme.Space.s)
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// The label of a row that opens another page: an optional icon, the title, a muted value and a
/// chevron. Put it in a `NavigationLink` with `.buttonStyle(.plain)`, or a `Button`.
struct CalmLinkLabel: View {
    var title: String
    var value: String?
    var icon: String?
    var chevron = true
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, value: String? = nil, icon: String? = nil, chevron: Bool = true) {
        self.title = title
        self.value = value
        self.icon = icon
        self.chevron = chevron
    }

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        HStack(spacing: Theme.Space.m) {
            layout {
                if let icon {
                    Image(systemName: icon)
                        .font(.appBody.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: stacked ? nil : 24)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if !stacked { Spacer(minLength: Theme.Space.s) }
                if let value {
                    Text(value)
                        .font(.appBody)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(stacked ? nil : 1)
                        .truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: stacked)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if stacked { Spacer(minLength: 0) }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.textQuaternary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Theme.Space.s)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A picker row: the title at the leading side, the system menu picker with the choice at the
/// trailing side. The menu is the system control, kept inside the card.
struct CalmPickerRow<Value: Hashable, Options: View>: View {
    var title: String
    @Binding var selection: Value
    @ViewBuilder var options: () -> Options
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, selection: Binding<Value>, @ViewBuilder options: @escaping () -> Options) {
        self.title = title
        self._selection = selection
        self.options = options
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        CalmRow {
            layout {
                Text(title)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if !typeSize.isAccessibilitySize { Spacer(minLength: Theme.Space.s) }
                Picker(title, selection: $selection, content: options)
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(Theme.textSecondary)
            }
        }
    }
}

/// A text field row: the label at the leading side, the field at the trailing side in mono.
struct CalmFieldRow: View {
    var label: String
    var prompt: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var secure = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var field: some View {
        Group {
            if secure {
                SecureField(label, text: $text, prompt: Text(prompt))
            } else {
                TextField(label, text: $text, prompt: Text(prompt))
            }
        }
        .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        .font(Theme.mono)
        .foregroundStyle(Theme.textPrimary)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(keyboard)
    }

    var body: some View {
        CalmRow {
            if typeSize.isAccessibilitySize {
                // The label sits above the field, so neither one breaks a word.
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(label).foregroundStyle(Theme.textPrimary)
                    field
                }
            } else {
                LabeledContent(label) { field }
            }
        }
    }
}

/// A row that folds more rows of the same card away. The rows show under a hairline when open.
struct CalmDisclosure<Content: View>: View {
    var title: String
    var value: String?
    @Binding var expanded: Bool
    @ViewBuilder var rows: () -> Content

    init(_ title: String, value: String? = nil, expanded: Binding<Bool>,
         @ViewBuilder rows: @escaping () -> Content) {
        self.title = title
        self.value = value
        self._expanded = expanded
        self.rows = rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Theme.Motion.quick) { expanded.toggle() }
            } label: {
                HStack(spacing: Theme.Space.m) {
                    Text(title)
                        .font(.appBody)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let value {
                        Text(value)
                            .font(Theme.mono)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Image(systemName: "chevron.right")
                        .font(.appFootnote.weight(.semibold))
                        .foregroundStyle(Theme.textQuaternary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, Theme.Space.s)
                .padding(.horizontal, Theme.Space.l)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            if expanded {
                Hairline()
                HairlineStack(content: rows())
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
