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
struct SystemTabShell<Page: View, TopBar: View, Composer: View, TabStrip: View>: View {
    @Environment(\.channelAccent) private var channelAccent
    var tabs: [ShellTab]
    @Binding var selection: ShellTab
    var onChatReselected: () -> Void = {}
    /// Opens the Sessions sheet from the round corner button at the trailing end of the tab bar's
    /// line (item 138). Nil draws no button, as in the public edition, where Sessions is a tab.
    var onSessions: (() -> Void)?
    var composerOnly: Bool = false
    /// The page of a tab, with its push report.
    @ViewBuilder var page: (ShellTab) -> Page
    /// The round buttons over the top of every page.
    @ViewBuilder var topBar: () -> TopBar
    /// The chat box at the bottom of the selected page. Empty in the public edition, whose Chat
    /// page draws its own box.
    @ViewBuilder var composer: (CGFloat) -> Composer
    @ViewBuilder var tabStrip: (Binding<ShellTab>) -> TabStrip
    /// A count that needs the owner, per tab, shown as the tab's badge. Zero shows none.
    var badge: (ShellTab) -> Int = { _ in 0 }

    /// Follows the system bar's minimize, so the chat box moves down beside the one tab that is left.
    @State private var bar = TabBarMinimizer()
    /// True while a finger scrolls the page or the page glides after it.
    @State private var userScrolling = false
    /// The tabs whose page asked to hide the bottom bars (`ShellBottomBarsHidden`).
    @State private var barsHidden: Set<ShellTab> = []
    /// The tabs that show a pushed page (`ShellPagePushedKey`). A pushed page shows only its back
    /// button: no round buttons and no bottom bars (owner, 2026-12-11).
    @State private var pushedTabs: Set<ShellTab> = []
    /// True while the on-screen keyboard is up.
    @State private var keyboardUp = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tabHost = TabHost()

    private var buttonSelection: Binding<ShellTab> {
        Binding(get: { selection }, set: { next in
            guard next != selection else {
                if next == .chat { onChatReselected() }
                return
            }
            if !reduceMotion { tabHost.crossfade() }
            selection = next
        })
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(tabs) { item in
                Tab(value: item) {
                    page(item)
                        .onScrollPhaseChange { _, phase in
                            guard item == selection else { return }
                            userScrolling = phase == .interacting || phase == .decelerating
                            #if DEBUG && targetEnvironment(simulator)
                            DebugState.shared.phase = "\(phase)"
                            #endif
                        }
                        .onScrollGeometryChange(for: CGFloat.self) {
                            TabBarMinimizer.offset(y: $0.contentOffset.y, content: $0.contentSize.height,
                                                   container: $0.containerSize.height,
                                                   top: $0.contentInsets.top, bottom: $0.contentInsets.bottom)
                        } action: { _, y in
                            guard item == selection else { return }
                            #if DEBUG && targetEnvironment(simulator)
                            DebugState.shared.offset = y
                            #endif
                            let track = userScrolling && item != .chat && !ShellTab.shellOwnsComposer
                            #if DEBUG && targetEnvironment(simulator)
                            MotionTrace.shared.byUser = track
                            #endif
                            withAnimation(motion) { bar.scrolled(to: y, byUser: track) }
                        }
                        #if DEBUG && targetEnvironment(simulator)
                        // The motion trace keeps the raw numbers, so a recorded pull past the end can be
                        // replayed into `TabBarMinimizer.offset`.
                        .onScrollGeometryChange(for: MotionTrace.Geometry.self) {
                            MotionTrace.Geometry(y: $0.contentOffset.y, content: $0.contentSize.height,
                                                 container: $0.containerSize.height,
                                                 top: $0.contentInsets.top, bottom: $0.contentInsets.bottom)
                        } action: { _, geometry in
                            if item == selection { MotionTrace.shared.geometry = geometry }
                        }
                        #endif
                        // Only a finger reversal can reopen the chat bar. The elastic return,
                        // a row growing and a programmatic jump all move the content offset.
                        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
                            guard item == selection, item == .chat, !keyboardUp,
                                  abs(value.translation.height) > abs(value.translation.width) else { return }
                            if value.translation.height > 0 {
                                expand()
                            } else if bar.canMinimize {
                                withAnimation(motion) { bar.minimize() }
                            }
                        }, isEnabled: item == .chat && !composerOnly)
                        .onPreferenceChange(ShellBottomBarsHidden.self) { hidden in
                            withAnimation(motion) {
                                if hidden { barsHidden.insert(item) } else { barsHidden.remove(item) }
                            }
                        }
                        .onPreferenceChange(ShellPagePushedKey.self) { value in
                            guard let value else { return }
                            withAnimation(motion) {
                                if value { pushedTabs.insert(item) } else { pushedTabs.remove(item) }
                            }
                        }
                        .modifier(ShellTopLayer(hidden: pushedTabs.contains(item), bar: topBar))
                        .scrollEdgeEffectStyle(.soft, for: .bottom)
                        // The system bar cannot match the chat box in width and height and cannot
                        // follow the box on scroll (owner, 2026-12-11), so the shell draws its own.
                        .toolbarVisibility(.hidden, for: .tabBar)
                        .safeAreaBar(edge: .bottom, spacing: 0) {
                            // Only the selected tab draws the bars, so one text field holds the draft.
                            if item == selection && !barsHidden.contains(item) && !pushedTabs.contains(item) {
                                if composerOnly { composer(0) } else { bottomBars.uiProbe("shell.bars") }
                            }
                        }
                } label: {
                    // Icon only. The name is the VoiceOver label.
                    Image(systemName: item.symbol)
                        .accessibilityLabel(item.title)
                }
                .badge(badge(item))
            }
        }
        .onAppear {
            #if DEBUG
            // Screenshots only: `-KessikSampleMinimized` starts with the tab bar minimized, and
            // `-KessikSampleSessions` opens the Sessions sheet from the corner button's action.
            if SampleFlag.on("-KessikSampleMinimized") { bar.scrolled(to: 100) }
            if SampleFlag.on("-KessikSampleSessions") { onSessions?() }
            #endif
        }
        #if DEBUG && targetEnvironment(simulator)
        .modifier(UITestShellHook(selection: $selection, minimized: bar.minimized, keyboardUp: keyboardUp))
        .modifier(MotionTraceHook(minimized: bar.minimized, drop: bar.minimized && !keyboardUp ? Self.boxDrop : 0))
        #endif
        .onChange(of: selection) { expand() }
        // The box rides the keyboard, and the tab bar steps aside while it is up.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            expand()
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
    }

    /// How far the box moves down when the bar is minimized.
    private static var boxDrop: CGFloat { BottomBarMetrics.height + Theme.Space.s + Theme.Space.xs }

    /// The chat box over the tab bar, both as wide as the screen less `BottomBarMetrics.side` and
    /// `BottomBarMetrics.height` high. Minimized: one round button for the current tab, with the box
    /// beside it on the same line. A tap on the round button brings the tab bar back. The Sessions
    /// corner button sits at the trailing end of the tab bar's line, and the tab bar is narrower by
    /// its width (item 138). Minimized, it folds away with the tabs.
    private var bottomBars: some View {
        // The bars keep one height whether minimized or not: the box moves down by an offset and the
        // tab bar fades in place. A change of height would change the page's bottom inset, move its
        // offset, and read as a scroll that undoes the change (the jitter on a scroll up, 2026-12-11).
        // The box carries its own `Theme.Space.xs` bottom padding, so it moves down that much more
        // to sit on the line of the round buttons (owner, 2026-12-11: the three were not aligned).
        let drop = Self.boxDrop
        let side = BottomBarMetrics.height + Theme.Space.s
        // Minimized, the Sessions button folds away with the tabs: one round button is left, on
        // the leading side, and the box takes the rest of the line (owner, 2026-12-11).
        let corner = onSessions != nil && !keyboardUp && !bar.minimized
        return ZStack(alignment: .bottomLeading) {
            VStack(spacing: Theme.Space.s) {
                let down = bar.minimized && !keyboardUp ? drop : 0
                composer(down)
                    .padding(.leading, down == 0 ? 0 : side)
                    .zIndex(1)
                if !keyboardUp {
                    tabStrip(buttonSelection)
                        .background(TabHostReader(host: tabHost))
                        .opacity(bar.minimized ? 0 : 1)
                        .offset(y: bar.minimized ? Theme.Space.l : 0)
                        .allowsHitTesting(!bar.minimized)
                        .accessibilityHidden(bar.minimized)
                        .padding(.trailing, corner ? side : 0)
                }
            }
            if bar.minimized && !keyboardUp {
                minimizedTab
                    .padding(.leading, BottomBarMetrics.side)
                    .padding(.bottom, Theme.Space.xs)
                    .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
            }
            if corner, let onSessions {
                SessionsCornerButton(action: onSessions)
                    .padding(.trailing, BottomBarMetrics.side)
                    .padding(.bottom, Theme.Space.xs)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }
    }

    /// The current tab as one round button, the size of a bar.
    private var minimizedTab: some View {
        let count = badge(selection)
        return Button {
            expand()
            if selection == .chat { onChatReselected() }
        } label: {
            Group {
                #if KESSIK_HOME
                DestinationIcon(destination: selection == .chat ? .chat : .tasks)
                #else
                Image(systemName: selection.symbol)
                #endif
            }
                .symbolVariant(.fill)
                .symbolRenderingMode(.hierarchical)
                .imageScale(.large)
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(channelAccent)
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

/// Blend the rendered tabs so the outgoing page stays visible while TabView replaces it.
/// Keep the transition inside the tab controller, below sheets and the drawer.
@MainActor
private final class TabHost {
    weak var anchor: UIViewController?

    func crossfade() {
        guard let layer = anchor?.tabBarController?.view.layer else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.25
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(fade, forKey: "tabFade")
    }
}

private struct TabHostReader: UIViewControllerRepresentable {
    let host: TabHost

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        host.anchor = controller
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// The round Sessions button at the trailing end of the bottom bars (item 138): the size of the
/// minimized tab, on the tab bar's line. It opens the Sessions sheet. Both shells draw it: this
/// one on iOS 26 and later, `PillTabBar`'s trailing slot on iOS 17 and 18.
struct SessionsCornerButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "terminal")
                .symbolVariant(.fill)
                .symbolRenderingMode(.hierarchical)
                .imageScale(.large)
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(.tint)
                .frame(width: BottomBarMetrics.height, height: BottomBarMetrics.height)
                .floatingSurface(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Sessions")
        .accessibilityHint("Lists the Claude sessions on your Macs")
        .accessibilityIdentifier("sessions-corner")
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
/// Only a change to minimized should update the shell and its pages. Keep the scroll
/// history out of observation so a fast swipe does not rebuild the chat every frame.
@Observable
final class TabBarMinimizer {
    static let travel: CGFloat = 6
    static let topZone: CGFloat = 40

    /// After a change, this much travel must pass before the next change, so one bounce or one
    /// inset change never undoes it.
    static let settle: CGFloat = 24

    private(set) var minimized = false
    /// The offset of the last change of state.
    @ObservationIgnored private var changedAt: CGFloat?
    /// Where the current run of scrolling in one direction started.
    @ObservationIgnored private var anchor: CGFloat = 0
    @ObservationIgnored private var last: CGFloat = 0

    /// Reports the page's new vertical offset (0 at the top). `byUser` is false for a scroll that code
    /// made (the chat's jump to its newest message): it moves the anchor and never changes the state.
    func scrolled(to y: CGFloat, byUser: Bool = true) {
        guard byUser else {
            last = y
            anchor = y
            return
        }
        // A turn in direction starts a new run from the last offset.
        if (y > last && last < anchor) || (y < last && last > anchor) { anchor = last }
        last = y
        let before = minimized
        if let changedAt, y > 0, abs(y - changedAt) < Self.settle { return }
        if y <= 0, minimized {
            minimized = false
        } else if !minimized, y - anchor > Self.travel, y > Self.topZone {
            minimized = true
        } else if minimized, anchor - y > Self.travel {
            minimized = false
        }
        if minimized != before {
            anchor = y
            changedAt = y
        }
    }

    /// The page's vertical offset for `scrolled(to:)`: 0 at the top, held at the bottom end. A pull
    /// past the bottom and its bounce back read as no move, so the bounce never expands the bar
    /// (owner, 2026-12-11). A pull past the top reads below 0, and the top rule expands.
    static func offset(y: CGFloat, content: CGFloat, container: CGFloat, top: CGFloat, bottom: CGFloat) -> CGFloat {
        let end = max(0, content + top + bottom - container)
        return min(y + top, end)
    }

    var canMinimize: Bool { last > Self.topZone }

    func minimize() {
        minimized = true
        anchor = last
        changedAt = nil
    }

    /// Expands at once, for a tap on the minimized tab, a tab change or a sent message.
    func expand() {
        minimized = false
        anchor = last
        changedAt = nil
    }
}
