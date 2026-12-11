import SwiftUI

// The iOS 26 shell (item 96): the system tab bar, icons only, that minimizes while the page
// scrolls down and comes back only on a scroll up. `Shell` picks it on iOS 26 and later and keeps
// the floating `PillTabBar` on iOS 17 and 18.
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

    var body: some View {
        TabView(selection: $selection) {
            ForEach(tabs) { item in
                Tab(value: item) {
                    page(item)
                        .modifier(ShellTopLayer(bar: topBar))
                        .scrollEdgeEffectStyle(.soft, for: .bottom)
                        .safeAreaBar(edge: .bottom, spacing: 0) {
                            // Only the selected tab draws a box, so one text field holds the draft.
                            if item == selection { composer() }
                        }
                } label: {
                    // Icon only. The name is the VoiceOver label.
                    Image(systemName: item.symbol)
                        .accessibilityLabel(item.title)
                }
                .badge(badge(item))
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}
