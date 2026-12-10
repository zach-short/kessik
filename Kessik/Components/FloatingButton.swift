import SwiftUI

/// A small mark on a floating button or a tab: a dot, or a count.
enum FloatingBadge: Equatable {
    case dot
    case count(Int)

    /// The text in the badge. A dot has none, and a count over 99 shows as "99+".
    var text: String? {
        switch self {
        case .dot: nil
        case .count(let n): n > 99 ? "99+" : String(max(n, 0))
        }
    }

    /// What VoiceOver reads after the button's own label.
    var accessibilityText: String {
        switch self {
        case .dot: "New"
        case .count(let n): "\(max(n, 0)) new"
        }
    }

    /// A count of zero or less draws nothing, so a caller can pass its count as it is.
    static func from(count: Int) -> FloatingBadge? { count > 0 ? .count(count) : nil }
}

/// The floating surface under the round buttons, the pill tab bar and the pill composer: the
/// system glass on iOS 26 and later, the thin system material before it. Colors come from `Theme`.
struct FloatingSurface<S: Shape>: ViewModifier {
    var shape: S

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Theme.stroke))
        }
    }
}

extension View {
    /// Puts the view on the floating surface, clipped to `shape`.
    func floatingSurface<S: Shape>(in shape: S) -> some View { modifier(FloatingSurface(shape: shape)) }
}

/// A round floating button: a 44 pt circle on the floating surface with an SF Symbol or a custom
/// view, an optional badge, and an accessibility label that the caller must supply. It knows
/// nothing of the feature it opens.
struct FloatingButton<Label: View>: View {
    /// What VoiceOver reads. Required, because the button shows only an icon.
    let accessibilityLabel: String
    var tint: Color = Theme.textPrimary
    var badge: FloatingBadge?
    /// True inside a `FloatingCapsule`, which draws the one surface for the whole group.
    var inCapsule = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    init(accessibilityLabel: String, tint: Color = Theme.textPrimary, badge: FloatingBadge? = nil,
         inCapsule: Bool = false, action: @escaping () -> Void, @ViewBuilder label: @escaping () -> Label) {
        self.accessibilityLabel = accessibilityLabel
        self.tint = tint
        self.badge = badge
        self.inCapsule = inCapsule
        self.action = action
        self.label = label
    }

    /// The circle grows a little with the text size, up to a limit, so the icon never clips.
    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = FloatingButtonMetrics.diameter

    var body: some View {
        let diameter = FloatingButtonMetrics.diameter(scaled: scaled)
        Button(action: action) {
            label()
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(tint)
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
        }
        .buttonStyle(FloatingPressStyle())
        .modifier(OptionalSurface(enabled: !inCapsule))
        .overlay(alignment: .topTrailing) {
            if let badge { BadgeView(badge: badge).offset(x: 2, y: -2) }
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(badge?.accessibilityText ?? "")
        // The icon keeps a capped size, so a long press shows the label large.
        .accessibilityShowsLargeContentViewer { Text(accessibilityLabel) }
    }
}

extension FloatingButton where Label == Image {
    /// A round button with an SF Symbol.
    init(systemImage: String, accessibilityLabel: String, tint: Color = Theme.textPrimary,
         badge: FloatingBadge? = nil, inCapsule: Bool = false, action: @escaping () -> Void) {
        self.init(accessibilityLabel: accessibilityLabel, tint: tint, badge: badge, inCapsule: inCapsule,
                  action: action) { Image(systemName: systemImage) }
    }
}

/// Several round buttons on one floating capsule, such as the Macs button and the avatar at the
/// top right. Build the buttons inside it with `inCapsule: true`.
struct FloatingCapsule<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 0) { content() }
            .floatingSurface(in: Capsule())
    }
}

enum FloatingButtonMetrics {
    /// The smallest hit area, and the size at the default text size.
    static let diameter: CGFloat = 44
    /// The largest the circle grows at accessibility text sizes.
    static let maxDiameter: CGFloat = 60

    static func diameter(scaled: CGFloat) -> CGFloat { min(max(scaled, diameter), maxDiameter) }
}

/// The badge: a small neutral capsule, not the accent, which belongs to the one primary action
/// and the selected tab.
struct BadgeView: View {
    var badge: FloatingBadge

    var body: some View {
        Group {
            if let text = badge.text {
                Text(text)
                    .font(.appCaption2.weight(.bold))
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .monospacedDigit()
                    .foregroundStyle(Theme.background)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(Theme.textPrimary, in: Capsule())
            } else {
                Circle()
                    .fill(Theme.textPrimary)
                    .frame(width: 10, height: 10)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct OptionalSurface: ViewModifier {
    var enabled: Bool

    func body(content: Content) -> some View {
        if enabled { content.floatingSurface(in: Circle()) } else { content }
    }
}

private struct FloatingPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

#Preview("Floating buttons") {
    FloatingButtonsPreview()
}

#Preview("Floating buttons, AX5") {
    FloatingButtonsPreview().environment(\.dynamicTypeSize, .accessibility5)
}

private struct FloatingButtonsPreview: View {
    var body: some View {
        HStack(spacing: Theme.Space.m) {
            FloatingButton(systemImage: "line.3.horizontal", accessibilityLabel: "Open the menu") {}
            Spacer()
            FloatingButton(systemImage: "circle.hexagongrid", accessibilityLabel: "Status", tint: Theme.online) {}
            Spacer()
            FloatingCapsule {
                FloatingButton(systemImage: "desktopcomputer", accessibilityLabel: "Macs",
                               badge: .count(2), inCapsule: true) {}
                FloatingButton(systemImage: "person.crop.circle", accessibilityLabel: "Settings",
                               inCapsule: true) {}
            }
        }
        .padding(Theme.Space.l)
        .background(Theme.background)
    }
}
