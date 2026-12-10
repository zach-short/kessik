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

/// The drawer: a raised panel that follows the finger. It opens with a swipe in from the left edge
/// (on a root page only), closes with a swipe to the left or a tap on the dim backdrop, and settles
/// on a spring. The backdrop dims in step with the panel, and `progress` (0 closed, 1 open) lets
/// the page behind scale a little for depth. The app mark and name sit at the top, then a first
/// section slot (Channels in Kessik Home), then a hairline and the places given as data. It is a
/// container only: it knows no feature. Put it in an overlay over the whole screen. It passes
/// touches through everywhere except its own edge strip while it is closed.
struct Drawer<ID: Hashable, FirstSection: View>: View {
    @Binding var isOpen: Bool
    var title: String
    var places: [DrawerPlace<ID>]
    var onSelect: (ID) -> Void
    var hasFirstSection: Bool
    @ViewBuilder var firstSection: () -> FirstSection
    /// False on a pushed page, where the left edge belongs to the swipe-to-go-back gesture.
    var edgeSwipe: Bool
    /// 0 closed to 1 open, written as the panel moves. The shell scales the page behind with it.
    @Binding var progress: CGFloat

    init(isOpen: Binding<Bool>, title: String = "Kessik", places: [DrawerPlace<ID>],
         edgeSwipe: Bool = true, progress: Binding<CGFloat> = .constant(0),
         onSelect: @escaping (ID) -> Void, @ViewBuilder firstSection: @escaping () -> FirstSection) {
        _isOpen = isOpen
        self.title = title
        self.places = places
        self.onSelect = onSelect
        self.hasFirstSection = true
        self.firstSection = firstSection
        self.edgeSwipe = edgeSwipe
        _progress = progress
    }

    /// How far open the panel is while a finger moves it (0 to 1). Nil when no drag is running.
    @State private var live: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    /// VoiceOver focus moves to the title when the drawer opens.
    @AccessibilityFocusState private var titleFocused: Bool

    /// The widest the panel gets, and the share of a narrow screen it takes.
    static var maxWidth: CGFloat { 320 }
    static var widthShare: CGFloat { 0.84 }
    /// The strip at the left edge that starts the open swipe.
    static var edgeWidth: CGFloat { 20 }
    /// The scale of the page behind when the drawer is fully open. Reduce Motion keeps it at 1.
    static var pageScaleOpen: CGFloat { 0.97 }

    static func width(in container: CGFloat) -> CGFloat { min(maxWidth, container * widthShare) }

    /// The scale of the page behind at `progress`.
    static func pageScale(progress: CGFloat, reduceMotion: Bool) -> CGFloat {
        reduceMotion ? 1 : 1 - (1 - pageScaleOpen) * min(max(progress, 0), 1)
    }

    /// A swipe to the left closes the drawer when it travels, or is flung, past a third of the
    /// panel. A swipe to the right does nothing.
    static func closes(translation: CGFloat, predictedEnd: CGFloat, width: CGFloat) -> Bool {
        let limit = -width / 3
        return translation < limit || predictedEnd < limit
    }

    /// How far open the panel is, 0 to 1, for a drag that began at `start` (0 closed, 1 open) and
    /// moved `translation` points.
    static func fraction(start: CGFloat, translation: CGFloat, width: CGFloat) -> CGFloat {
        guard width > 0 else { return start }
        return min(max(start + translation / width, 0), 1)
    }

    /// Where the panel settles when the finger lifts: open when the predicted end is past half.
    static func settlesOpen(start: CGFloat, predictedEnd: CGFloat, width: CGFloat) -> Bool {
        fraction(start: start, translation: predictedEnd, width: width) > 0.5
    }

    /// The drag acts only when it travels more across than down, so the panel still scrolls.
    static func isHorizontal(_ translation: CGSize) -> Bool { abs(translation.width) > abs(translation.height) }

    func close() { isOpen = false }

    /// Picks a place: the drawer closes, then the caller acts.
    func select(_ id: ID) {
        isOpen = false
        onSelect(id)
    }

    private var settle: Animation { reduceMotion ? Theme.Motion.fade : Theme.Motion.settle }
    private var shown: CGFloat { live ?? (isOpen ? 1 : 0) }

    var body: some View {
        GeometryReader { proxy in
            let width = Self.width(in: proxy.size.width)
            let visible = shown > 0
            ZStack(alignment: .leading) {
                Theme.scrim
                    .ignoresSafeArea()
                    .opacity(shown)
                    .allowsHitTesting(visible)
                    .onTapGesture { close() }
                    .gesture(drag(start: 1, width: width))
                    .accessibilityLabel("Close the menu")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { close() }
                    .accessibilityHidden(!isOpen)
                panel
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .background {
                        let shape = UnevenRoundedRectangle(bottomTrailingRadius: Theme.Radius.sheet,
                                                           topTrailingRadius: Theme.Radius.sheet,
                                                           style: .continuous)
                        shape.fill(Theme.background)
                            .overlay(shape.fill(Theme.surface))
                            .shadow(color: .black.opacity(0.35 * shown), radius: 24, x: 8)
                            .ignoresSafeArea()
                    }
                    .offset(x: -width * (1 - shown))
                    .allowsHitTesting(visible)
                    .simultaneousGesture(drag(start: 1, width: width))
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(.escape) { close() }
                    .accessibilityHidden(!isOpen)
                if edgeSwipe, !isOpen {
                    Color.clear
                        .frame(width: Self.edgeWidth)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(drag(start: 0, width: width))
                        .accessibilityHidden(true)
                }
            }
            .animation(settle, value: isOpen)
            .onChange(of: shown) { _, now in
                if live != nil { progress = now }
            }
            .onChange(of: isOpen) { _, now in
                withAnimation(settle) { progress = now ? 1 : 0 }
                guard now else { return }
                // After the slide-in, so VoiceOver lands on the drawer and not on the screen under it.
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    titleFocused = true
                }
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isOpen)
    }

    /// One drag for both directions. `start` is how open the panel is where the drag begins: 1 on
    /// the panel and the backdrop, 0 on the edge strip.
    private func drag(start: CGFloat, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard Self.isHorizontal(value.translation) || live != nil else { return }
                live = Self.fraction(start: start, translation: value.translation.width, width: width)
            }
            .onEnded { value in
                guard live != nil else { return }
                let open = Self.settlesOpen(start: start, predictedEnd: value.predictedEndTranslation.width,
                                            width: width)
                withAnimation(settle) {
                    isOpen = open
                    live = nil
                    progress = open ? 1 : 0
                }
            }
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                header
                if hasFirstSection {
                    firstSection()
                    Rectangle().fill(Theme.stroke).frame(height: 1 / displayScale).accessibilityHidden(true)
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
         edgeSwipe: Bool = true, progress: Binding<CGFloat> = .constant(0),
         onSelect: @escaping (ID) -> Void) {
        self.init(isOpen: isOpen, title: title, places: places, edgeSwipe: edgeSwipe, progress: progress,
                  onSelect: onSelect) { EmptyView() }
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
        .buttonStyle(.rowPress(in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)))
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
