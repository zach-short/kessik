import SwiftUI

/// One place in the drawer that is not a tab, given as data (Remote, Drafts, Archived sessions).
struct DrawerPlace<ID: Hashable>: Identifiable {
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

/// The drawer: a panel that slides over from the left, with a dim backdrop. The app mark and name
/// at the top, then a first section slot (Channels in Kessik Home), then a divider and the places
/// given as data. A tap on the backdrop, a swipe to the left or a pick closes it. It is a
/// container only: it knows no feature. Put it in an overlay over the whole screen.
struct Drawer<ID: Hashable, FirstSection: View>: View {
    @Binding var isOpen: Bool
    var title: String
    var places: [DrawerPlace<ID>]
    var onSelect: (ID) -> Void
    var hasFirstSection: Bool
    @ViewBuilder var firstSection: () -> FirstSection

    init(isOpen: Binding<Bool>, title: String = "Kessik", places: [DrawerPlace<ID>],
         onSelect: @escaping (ID) -> Void, @ViewBuilder firstSection: @escaping () -> FirstSection) {
        _isOpen = isOpen
        self.title = title
        self.places = places
        self.onSelect = onSelect
        self.hasFirstSection = true
        self.firstSection = firstSection
    }

    @GestureState private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// VoiceOver focus moves to the title when the drawer opens.
    @AccessibilityFocusState private var titleFocused: Bool

    /// The widest the panel gets, and the share of a narrow screen it takes.
    static var maxWidth: CGFloat { 320 }
    static var widthShare: CGFloat { 0.84 }

    static func width(in container: CGFloat) -> CGFloat { min(maxWidth, container * widthShare) }

    /// A swipe to the left closes the drawer when it travels, or is flung, past a third of the
    /// panel. A swipe to the right does nothing.
    static func closes(translation: CGFloat, predictedEnd: CGFloat, width: CGFloat) -> Bool {
        let limit = -width / 3
        return translation < limit || predictedEnd < limit
    }

    /// The close swipe acts only when it travels more across than down, so the panel still
    /// scrolls.
    static func isHorizontal(_ translation: CGSize) -> Bool { abs(translation.width) > abs(translation.height) }

    func close() { isOpen = false }

    /// Picks a place: the drawer closes, then the caller acts.
    func select(_ id: ID) {
        isOpen = false
        onSelect(id)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = Self.width(in: proxy.size.width)
            ZStack(alignment: .leading) {
                if isOpen {
                    Theme.scrim
                        .ignoresSafeArea()
                        .onTapGesture { close() }
                        .accessibilityLabel("Close the menu")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { close() }
                        .transition(.opacity)
                    panel
                        .frame(width: width)
                        .frame(maxHeight: .infinity)
                        .background(Theme.background.ignoresSafeArea())
                        .offset(x: min(drag, 0))
                        .simultaneousGesture(swipe(width: width))
                        .transition(reduceMotion ? .opacity : .move(edge: .leading))
                        .accessibilityElement(children: .contain)
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape) { close() }
                }
            }
            // With Reduce Motion the panel fades in place instead of sliding.
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy, value: isOpen)
        }
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($drag) { value, state, _ in
                state = Self.isHorizontal(value.translation) ? value.translation.width : 0
            }
            .onEnded { value in
                if Self.isHorizontal(value.translation), Self.closes(translation: value.translation.width,
                               predictedEnd: value.predictedEndTranslation.width, width: width) {
                    close()
                }
            }
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                header
                if hasFirstSection {
                    firstSection()
                    Rectangle().fill(Theme.stroke).frame(height: 1)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(places) { place in
                        DrawerPlaceRow(place: place) { select(place.id) }
                    }
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(DrawerTopEdge())
        .task {
            // After the slide-in, so VoiceOver lands on the drawer and not on the screen under it.
            try? await Task.sleep(for: .milliseconds(350))
            titleFocused = true
        }
    }

    private var header: some View {
        HStack(spacing: Theme.Space.m) {
            Image("AppMark")
                .resizable()
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.appTitle3.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
        }
    }
}

extension Drawer where FirstSection == EmptyView {
    /// A drawer with only the places, as in the public edition, which has no channels.
    init(isOpen: Binding<Bool>, title: String = "Kessik", places: [DrawerPlace<ID>],
         onSelect: @escaping (ID) -> Void) {
        self.init(isOpen: isOpen, title: title, places: places, onSelect: onSelect) { EmptyView() }
        hasFirstSection = false
    }
}

/// The mark and the name sit at the top of the panel, so the iOS 26 scroll edge blur stays off
/// there, as in `SheetScaffold`.
private struct DrawerTopEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

private struct DrawerPlaceRow<ID: Hashable>: View {
    var place: DrawerPlace<ID>
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: place.systemImage)
                    .font(.appBody.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(place.label)
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Space.s)
                if let badge = place.badge { BadgeView(badge: badge) }
            }
            .frame(minHeight: FloatingButtonMetrics.diameter)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place.label)
        .accessibilityValue(place.badge?.accessibilityText ?? "")
    }
}

#Preview("Drawer") {
    DrawerPreview()
}

#Preview("Drawer, AX5") {
    DrawerPreview().environment(\.dynamicTypeSize, .accessibility5)
}

private struct DrawerPreview: View {
    @State private var open = true

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            Button("Open the drawer") { open = true }
        }
        .overlay {
            Drawer(isOpen: $open, title: "Kessik Home", places: [
                DrawerPlace("remote", label: "Remote", systemImage: "av.remote"),
                DrawerPlace("drafts", label: "Drafts", systemImage: "doc.text", badge: .count(2)),
                DrawerPlace("archived", label: "Archived sessions", systemImage: "archivebox"),
            ], onSelect: { _ in }) {
                SectionLabel("Channels")
                Text("Channels show here.")
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
