import SwiftUI

enum FloatingBadge: Equatable {
    case dot
    case count(Int)

    var text: String? {
        switch self {
        case .dot: nil
        case .count(let n): n > 99 ? "99+" : String(max(n, 0))
        }
    }

    var accessibilityText: String {
        switch self {
        case .dot: "New"
        case .count(let n): "\(max(n, 0)) new"
        }
    }

    static func from(count: Int) -> FloatingBadge? { count > 0 ? .count(count) : nil }
}

struct FloatingSurface<S: Shape>: ViewModifier {
    var shape: S

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.stroke(Theme.stroke))
                .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
        }
    }
}

extension View {
    func floatingSurface<S: Shape>(in shape: S) -> some View { modifier(FloatingSurface(shape: shape)) }
}

struct FloatingButton<Label: View>: View {
    let accessibilityLabel: String
    var tint: Color = Theme.textPrimary
    var badge: FloatingBadge?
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

    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = FloatingButtonMetrics.diameter

    var body: some View {
        let diameter = FloatingButtonMetrics.diameter(scaled: scaled)
        Button(action: action) {
            label()
                .imageScale(.large)
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(tint)
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
        }
        .modifier(RoundButtonChrome(surface: !inCapsule))
        .overlay(alignment: .topTrailing) {
            if let badge { BadgeView(badge: badge).offset(x: 2, y: -2) }
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(badge?.accessibilityText ?? "")
        .accessibilityShowsLargeContentViewer { Text(accessibilityLabel) }
    }
}

extension FloatingButton where Label == Image {
    init(systemImage: String, accessibilityLabel: String, tint: Color = Theme.textPrimary,
         badge: FloatingBadge? = nil, inCapsule: Bool = false, action: @escaping () -> Void) {
        self.init(accessibilityLabel: accessibilityLabel, tint: tint, badge: badge, inCapsule: inCapsule,
                  action: action) { Image(systemName: systemImage) }
    }
}

struct FloatingCapsule<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        let row = HStack(spacing: 0) { content() }
        if #available(iOS 26.0, *) {
            row.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            row.floatingSurface(in: Capsule())
        }
    }
}

enum FloatingButtonMetrics {
    static let diameter: CGFloat = 44
    static let maxDiameter: CGFloat = 60

    static func diameter(scaled: CGFloat) -> CGFloat { min(max(scaled, diameter), maxDiameter) }
}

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

private struct RoundButtonChrome: ViewModifier {
    var surface: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            if surface {
                content.buttonStyle(.plain).glassEffect(.regular.interactive(), in: Circle())
            } else {
                content.buttonStyle(.plain)
            }
        } else if surface {
            content.buttonStyle(PressStyle(scale: 0.92)).floatingSurface(in: Circle())
        } else {
            content.buttonStyle(PressStyle(scale: 0.92))
        }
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
