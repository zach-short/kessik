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
    var onSessions: (() -> Void)?
    var composerOnly: Bool = false
    @ViewBuilder var page: (ShellTab) -> Page
    @ViewBuilder var topBar: () -> TopBar
    @ViewBuilder var composer: (CGFloat) -> Composer
    @ViewBuilder var tabStrip: (Binding<ShellTab>) -> TabStrip
    var badge: (ShellTab) -> Int = { _ in 0 }

    @State private var bar = TabBarMinimizer()
    @State private var userScrolling = false
    @State private var barsHidden: Set<ShellTab> = []
    @State private var pushedTabs: Set<ShellTab> = []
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
                        .onScrollGeometryChange(for: MotionTrace.Geometry.self) {
                            MotionTrace.Geometry(y: $0.contentOffset.y, content: $0.contentSize.height,
                                                 container: $0.containerSize.height,
                                                 top: $0.contentInsets.top, bottom: $0.contentInsets.bottom)
                        } action: { _, geometry in
                            if item == selection { MotionTrace.shared.geometry = geometry }
                        }
                        #endif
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
                        .toolbarVisibility(.hidden, for: .tabBar)
                        .safeAreaBar(edge: .bottom, spacing: 0) {
                            if item == selection && !barsHidden.contains(item) && !pushedTabs.contains(item) {
                                if composerOnly { composer(0) } else { bottomBars.uiProbe("shell.bars") }
                            }
                        }
                } label: {
                    Image(systemName: item.symbol)
                        .accessibilityLabel(item.title)
                }
                .badge(badge(item))
            }
        }
        .onAppear {
            #if DEBUG
            if SampleFlag.on("-KessikSampleMinimized") { bar.scrolled(to: 100) }
            if SampleFlag.on("-KessikSampleSessions") { onSessions?() }
            #endif
        }
        #if DEBUG && targetEnvironment(simulator)
        .modifier(UITestShellHook(selection: $selection, minimized: bar.minimized, keyboardUp: keyboardUp))
        .modifier(MotionTraceHook(minimized: bar.minimized, drop: bar.minimized && !keyboardUp ? Self.boxDrop : 0))
        #endif
        .onChange(of: selection) { expand() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            expand()
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
    }

    private static var boxDrop: CGFloat { BottomBarMetrics.height + Theme.Space.s + Theme.Space.xs }

    private var bottomBars: some View {
        // The bars keep one height whether minimized or not: the box moves down by an offset and the
        // tab bar fades in place. A change of height would change the page's bottom inset, move its
        // offset, and read as a scroll that undoes the change (the jitter on a scroll up, 2026-12-11).
        // The box carries its own `Theme.Space.xs` bottom padding, so it moves down that much more
        // to sit on the line of the round buttons (owner, 2026-12-11: the three were not aligned).
        let drop = Self.boxDrop
        let side = BottomBarMetrics.height + Theme.Space.s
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

struct ShellBottomBarsHidden: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

@Observable
final class TabBarMinimizer {
    static let travel: CGFloat = 6
    static let topZone: CGFloat = 40

    static let settle: CGFloat = 24

    private(set) var minimized = false
    @ObservationIgnored private var changedAt: CGFloat?
    @ObservationIgnored private var anchor: CGFloat = 0
    @ObservationIgnored private var last: CGFloat = 0

    func scrolled(to y: CGFloat, byUser: Bool = true) {
        guard byUser else {
            last = y
            anchor = y
            return
        }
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

    func expand() {
        minimized = false
        anchor = last
        changedAt = nil
    }
}
