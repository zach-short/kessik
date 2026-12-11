import SwiftUI

// The iOS 26 shell (item 96): the system `TabView` holds the pages, but its tab bar is hidden.
// Since 2026-12-11 (owner) the shell draws its own tab bar (`PillTabBar`) under the chat box, the
// same width, height and padding as the box (`BottomBarMetrics`). A scroll down minimizes it to one
// round button with the box beside it; a scroll up or a tap on that button brings it back
// (`TabBarMinimizer`, the rule of the prototype). The system bar could not do either: its width is
// its own, and it expands only after a long scroll up. `Shell` picks this shell on iOS 26 and later
// and keeps the floating `PillTabBar` on iOS 17 and 18.
//
// Each tab's page carries the shell's two layers itself, inside the tab:
// - the top layer (the round buttons), so the page's own safe area starts below them. A layer
//   outside the `TabView` does not reach a page whose system navigation bar is hidden, which is
//   why items 101 and 104 needed a fixed 52 pt stopgap;
// - the bottom layer (the chat box in Kessik Home), so the box sits above the tab bar and rides
//   the keyboard, with the on-screen keyboard and with a hardware keyboard (item 95, finding F3).
//
// The chat box is not the system `tabViewBottomAccessory`: the accessory draws its own glass under
// the box, and the owner chose Kessik's own surface for the box (item 100). The SDK has no way to
// remove that glass, so the box is a bottom inset of each tab.

@available(iOS 26.0, *)
struct SystemTabShell<Page: View, TopBar: View, Composer: View>: View {
    var tabs: [ShellTab]
    @Binding var selection: ShellTab
    /// The page of a tab, with its push report.
    @ViewBuilder var page: (ShellTab) -> Page
    /// The round buttons over the top of every page.
    @ViewBuilder var topBar: () -> TopBar
    /// The chat box at the bottom of the selected page. Empty in the public edition, whose Chat
    /// page draws its own box.
    @ViewBuilder var composer: () -> Composer
    /// A count that needs the owner, per tab, shown as the tab's badge. Zero shows none.
    var badge: (ShellTab) -> Int = { _ in 0 }

    /// Follows the system bar's minimize, so the chat box moves down beside the one tab that is left.
    @State private var bar = TabBarMinimizer()
    /// True while a finger scrolls the page or the page glides after it.
    @State private var userScrolling = false
    /// The tabs whose page asked to hide the bottom bars (`ShellBottomBarsHidden`).
    @State private var barsHidden: Set<ShellTab> = []
    /// True while the on-screen keyboard is up.
    @State private var keyboardUp = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TabView(selection: $selection) {
            ForEach(tabs) { item in
                Tab(value: item) {
                    page(item)
                        .onScrollPhaseChange { _, phase in
                            guard item == selection else { return }
                            userScrolling = phase == .interacting || phase == .decelerating
                        }
                        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                            guard item == selection else { return }
                            var next = bar
                            if next.scrolled(to: y, byUser: userScrolling) {
                                withAnimation(motion) { bar = next }
                            } else {
                                bar = next
                            }
                        }
                        .onPreferenceChange(ShellBottomBarsHidden.self) { hidden in
                            withAnimation(motion) {
                                if hidden { barsHidden.insert(item) } else { barsHidden.remove(item) }
                            }
                        }
                        .modifier(ShellTopLayer(bar: topBar))
                        .scrollEdgeEffectStyle(.soft, for: .bottom)
                        // The system bar cannot match the chat box in width and height and cannot
                        // follow the box on scroll (owner, 2026-12-11), so the shell draws its own.
                        .toolbarVisibility(.hidden, for: .tabBar)
                        .safeAreaBar(edge: .bottom, spacing: 0) {
                            // Only the selected tab draws the bars, so one text field holds the draft.
                            if item == selection && !barsHidden.contains(item) { bottomBars }
                        }
                } label: {
                    // Icon only. The name is the VoiceOver label.
                    Image(systemName: item.symbol)
                        .accessibilityLabel(item.title)
                }
                .badge(badge(item))
            }
        }
        .onChange(of: selection) { _, _ in expand() }
        // The box rides the keyboard, and the tab bar steps aside while it is up.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            expand()
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
    }

    /// The chat box over the tab bar, both as wide as the screen less `BottomBarMetrics.side` and
    /// `BottomBarMetrics.height` high. Minimized: one round button for the current tab, with the box
    /// beside it on the same line. A tap on the round button brings the tab bar back.
    private var bottomBars: some View {
        ZStack(alignment: .bottomLeading) {
            VStack(spacing: Theme.Space.s) {
                composer()
                    .padding(.leading, bar.minimized ? BottomBarMetrics.height + Theme.Space.s : 0)
                if !bar.minimized && !keyboardUp {
                    PillTabBar(tabs: pillTabs, selection: $selection, bottomGap: Theme.Space.xs, fills: true)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            if bar.minimized && !keyboardUp {
                minimizedTab
                    .padding(.leading, BottomBarMetrics.side)
                    .padding(.bottom, Theme.Space.xs)
                    .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
            }
        }
    }

    private var pillTabs: [PillTab<ShellTab>] {
        tabs.map { item in
            let count = badge(item)
            return PillTab(item, label: item.title, systemImage: item.symbol, badge: count > 0 ? .count(count) : nil)
        }
    }

    /// The current tab as one round button, the size of a bar.
    private var minimizedTab: some View {
        let count = badge(selection)
        return Button(action: expand) {
            Image(systemName: selection.symbol)
                .symbolVariant(.fill)
                .symbolRenderingMode(.hierarchical)
                .imageScale(.large)
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Theme.accent)
                .overlay(alignment: .topTrailing) {
                    if count > 0 { BadgeView(badge: .count(count)).offset(x: 10, y: -6) }
                }
                .frame(width: BottomBarMetrics.height, height: BottomBarMetrics.height)
                .floatingSurface(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(selection.title)
        .accessibilityHint("Shows all tabs")
    }

    private var motion: Animation? { reduceMotion ? nil : Theme.Motion.standard }

    private func expand() {
        guard bar.minimized else { return }
        withAnimation(motion) { bar.expand() }
    }
}

/// True from a page that needs the bottom of the screen for its own bar, such as the Jobs page in
/// select mode: the shell then hides the chat box and its tab bar.
struct ShellBottomBarsHidden: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// When the chat box moves down beside the minimized tab bar, and back up. It copies the rule of the
/// system tab bar's `.onScrollDown` minimize and the prototype: a scroll down of more than `travel`
/// points, past `topZone` from the top, minimizes; a scroll up of more than `travel` points expands.
/// A tap on the minimized tab, a tab change and a sent message also expand (see `SystemTabShell`).
/// Pure, so a test drives it with offsets.
struct TabBarMinimizer: Equatable {
    static let travel: CGFloat = 6
    static let topZone: CGFloat = 40

    private(set) var minimized = false
    /// Where the current run of scrolling in one direction started.
    private var anchor: CGFloat = 0
    private var last: CGFloat = 0

    /// Reports the page's new vertical offset (0 at the top). `byUser` is false for a scroll that code
    /// made (the chat's jump to its newest message): it moves the anchor and never changes the state.
    /// Returns true when `minimized` changed.
    @discardableResult
    mutating func scrolled(to y: CGFloat, byUser: Bool = true) -> Bool {
        guard byUser else {
            last = y
            anchor = y
            return false
        }
        // A turn in direction starts a new run from the last offset.
        if (y > last && last < anchor) || (y < last && last > anchor) { anchor = last }
        last = y
        let before = minimized
        if y <= 0 {
            minimized = false
        } else if !minimized, y - anchor > Self.travel, y > Self.topZone {
            minimized = true
        } else if minimized, anchor - y > Self.travel {
            minimized = false
        }
        if minimized != before { anchor = y }
        return minimized != before
    }

    /// Expands at once, for a tap on the minimized tab, a tab change or a sent message.
    mutating func expand() {
        minimized = false
        anchor = last
    }
}
