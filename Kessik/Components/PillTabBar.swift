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

/// The floating tab bar for iOS 17 and 18: a capsule with N icon only tabs, the selected one in the
/// accent on one pill that slides to the new tab, and a trailing slot for one extra round button
/// (Sessions in Kessik Home). The capsule sits at the leading margin and the round button at the
/// trailing margin. On iOS 26 and later the shell uses the system tab bar instead (item 81).
/// The shared measures of the two bottom bars, the tab bar and the chat box, so they have the same
/// height, inner padding and side margin (owner, 2026-12-11; the prototype uses 58 pt for both).
enum BottomBarMetrics {
    /// The height of one bar: the tab bar, and the chat box on one line.
    static let height: CGFloat = 58
    /// The padding inside a bar, around the selected tab's pill and around the send circle.
    static let inset: CGFloat = 6
    /// The margin from the screen edge to each bar.
    static let side: CGFloat = Theme.Space.l
    /// The height of a tab button and of a button circle inside a bar.
    static var inner: CGFloat { height - 2 * inset }
}

struct PillTabBar<ID: Hashable, Trailing: View>: View {
    var tabs: [PillTab<ID>]
    @Binding var selection: ID
    /// The gap under the bar, above the home indicator, in points.
    var bottomGap: CGFloat
    /// True when the tabs' capsule fills the width (iOS 26, under the chat box of the same width).
    var fills = false
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionSpace

    init(tabs: [PillTab<ID>], selection: Binding<ID>, bottomGap: CGFloat = 8, fills: Bool = false,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.tabs = tabs
        _selection = selection
        self.bottomGap = bottomGap
        self.fills = fills
        self.trailing = trailing
    }

    /// The least width and height of one tab's touch target, in points.
    static var minTarget: CGFloat { BottomBarMetrics.inner }

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            HStack(spacing: 0) {
                ForEach(tabs) { tab in
                    PillTabButton(tab: tab, selected: tab.id == selection, space: selectionSpace) {
                        withAnimation(reduceMotion ? Theme.Motion.fade : .snappy(duration: 0.28, extraBounce: 0.12)) {
                            select(tab.id)
                        }
                    }
                }
            }
            .padding(BottomBarMetrics.inset)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: BottomBarMetrics.height)
            .floatingSurface(in: Capsule())
            if !fills {
                Spacer(minLength: Theme.Space.m)
                trailing()
            }
        }
        .padding(.horizontal, BottomBarMetrics.side)
        .padding(.bottom, bottomGap)
    }

    /// Picks a tab. An id that is not in `tabs` changes nothing.
    func select(_ id: ID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        selection = id
    }

    /// The selection to show: `selection` while it is one of `tabs`, else the first tab, for a tab
    /// that went away (Remote turned off in Settings). Nil when there are no tabs.
    static func resolve(_ selection: ID, in tabs: [PillTab<ID>]) -> ID? {
        tabs.contains(where: { $0.id == selection }) ? selection : tabs.first?.id
    }
}

extension PillTabBar where Trailing == EmptyView {
    /// A bar with no trailing button, such as the public edition, where Sessions is a tab.
    init(tabs: [PillTab<ID>], selection: Binding<ID>, bottomGap: CGFloat = 8, fills: Bool = false) {
        self.init(tabs: tabs, selection: selection, bottomGap: bottomGap, fills: fills) { EmptyView() }
    }
}

private struct PillTabButton<ID: Hashable>: View {
    @Environment(\.channelAccent) private var channelAccent
    var tab: PillTab<ID>
    var selected: Bool
    var space: Namespace.ID
    var action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: tab.systemImage)
                .symbolVariant(selected ? .fill : .none)
                .symbolRenderingMode(.hierarchical)
                .imageScale(.large)
                .font(.appBody.weight(.semibold))
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .symbolEffect(.bounce, value: reduceMotion ? false : selected)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .overlay(alignment: .topTrailing) {
                    if let badge = tab.badge { BadgeView(badge: badge).offset(x: 10, y: -6) }
                }
            .foregroundStyle(selected ? channelAccent : Theme.textSecondary)
            .padding(.horizontal, Theme.Space.m)
            .frame(maxWidth: .infinity, minHeight: PillTabBar<ID, EmptyView>.minTarget)
            .background {
                // One pill, drawn in the selected tab, that slides between tabs.
                // Reduce Motion: no matched geometry, so the pill fades in place and does not slide.
                if selected {
                    if reduceMotion {
                        Capsule().fill(Theme.surfaceRaised).transition(.opacity)
                    } else {
                        Capsule().fill(Theme.surfaceRaised)
                            .matchedGeometryEffect(id: "selection", in: space)
                    }
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(tab.label)
        .accessibilityValue(tab.badge?.accessibilityText ?? "")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        // No word shows on the bar; a long press shows the name large.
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
