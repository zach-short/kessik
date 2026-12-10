import SwiftUI

/// One tab of the pill tab bar, given as data, so each edition passes its own tabs.
struct PillTab<ID: Hashable>: Identifiable {
    let id: ID
    var label: String
    var systemImage: String
    var badge: FloatingBadge?

    init(_ id: ID, label: String, systemImage: String, badge: FloatingBadge? = nil) {
        self.id = id
        self.label = label
        self.systemImage = systemImage
        self.badge = badge
    }
}

/// The floating tab bar: a capsule with N tabs, the selected one in the accent, and a trailing
/// slot for one extra round button (Sessions in Kessik Home). It is drawn over the content, and
/// the system tab bar stays hidden: the system bar cannot hold a separate round button that opens
/// a sheet on iOS 17, and its search-role tab is a tab, not a button.
struct PillTabBar<ID: Hashable, Trailing: View>: View {
    var tabs: [PillTab<ID>]
    @Binding var selection: ID
    @ViewBuilder var trailing: () -> Trailing

    init(tabs: [PillTab<ID>], selection: Binding<ID>, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.tabs = tabs
        _selection = selection
        self.trailing = trailing
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            HStack(spacing: 0) {
                ForEach(tabs) { tab in
                    PillTabButton(tab: tab, selected: tab.id == selection,
                                  showsLabel: Self.showsLabels(at: typeSize)) { select(tab.id) }
                }
            }
            .padding(Theme.Space.xs)
            .floatingSurface(in: Capsule())
            trailing()
        }
    }

    /// Picks a tab. An id that is not in `tabs` changes nothing.
    func select(_ id: ID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        selection = id
    }

    /// The labels drop at accessibility text sizes, where five words would not fit on one bar.
    /// The icons stay, and so does each tab's accessibility label.
    static func showsLabels(at size: DynamicTypeSize) -> Bool { !size.isAccessibilitySize }

    /// The selection to show: `selection` while it is one of `tabs`, else the first tab, for a tab
    /// that went away (Remote turned off in Settings). Nil when there are no tabs.
    static func resolve(_ selection: ID, in tabs: [PillTab<ID>]) -> ID? {
        tabs.contains(where: { $0.id == selection }) ? selection : tabs.first?.id
    }
}

extension PillTabBar where Trailing == EmptyView {
    /// A bar with no trailing button, such as the public edition, where Sessions is a tab.
    init(tabs: [PillTab<ID>], selection: Binding<ID>) {
        self.init(tabs: tabs, selection: selection) { EmptyView() }
    }
}

private struct PillTabButton<ID: Hashable>: View {
    var tab: PillTab<ID>
    var selected: Bool
    var showsLabel: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: tab.systemImage)
                    .font(.appBody.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .overlay(alignment: .topTrailing) {
                        if let badge = tab.badge { BadgeView(badge: badge).offset(x: 10, y: -6) }
                    }
                if showsLabel {
                    Text(tab.label)
                        .font(.appCaption2.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(selected ? Theme.accent : Theme.textSecondary)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.xs)
            .frame(minWidth: FloatingButtonMetrics.diameter, minHeight: FloatingButtonMetrics.diameter)
            .background {
                if selected { Capsule().fill(Theme.surfaceRaised) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityValue(tab.badge?.accessibilityText ?? "")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        // The label drops at accessibility sizes; a long press still shows it large.
        .accessibilityShowsLargeContentViewer {
            Image(systemName: tab.systemImage)
            Text(tab.label)
        }
    }
}

#Preview("Pill tab bar") {
    PillTabBarPreview()
}

#Preview("Pill tab bar, AX5") {
    PillTabBarPreview().environment(\.dynamicTypeSize, .accessibility5)
}

private struct PillTabBarPreview: View {
    @State private var tab = "chat"

    var body: some View {
        VStack(spacing: Theme.Space.xl) {
            PillTabBar(tabs: [
                PillTab("chat", label: "Chat", systemImage: "bubble.left"),
                PillTab("tasks", label: "Tasks", systemImage: "checklist", badge: .count(3)),
                PillTab("work", label: "Work", systemImage: "tray.full"),
            ], selection: $tab) {
                FloatingButton(systemImage: "terminal", accessibilityLabel: "Sessions", badge: .dot) {}
            }
            PillTabBar(tabs: [
                PillTab("chat", label: "Sessions", systemImage: "terminal"),
                PillTab("remote", label: "Remote", systemImage: "av.remote"),
            ], selection: $tab)
        }
        .padding(Theme.Space.l)
        .background(Theme.background)
    }
}
