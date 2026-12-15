#if KESSIK_HOME
import SwiftUI

/// The order is the same in the header, the bottom bar and the drawer.
enum HomeDestination: String, CaseIterable {
    case home = "Home", chat = "Chat", tasks = "Tasks"
}

/// A single rounded stroke on a 24 point grid, including the interior marks.
struct DestinationIcon: View {
    let destination: HomeDestination

    var body: some View {
        Path { path in
            switch destination {
            case .home:
                path.move(to: CGPoint(x: 3.4, y: 11))
                path.addQuadCurve(to: CGPoint(x: 5.2, y: 7.7), control: CGPoint(x: 3.4, y: 9))
                path.addLine(to: CGPoint(x: 10, y: 4))
                path.addQuadCurve(to: CGPoint(x: 14, y: 4), control: CGPoint(x: 12, y: 2.4))
                path.addLine(to: CGPoint(x: 18.8, y: 7.7))
                path.addQuadCurve(to: CGPoint(x: 20.6, y: 11), control: CGPoint(x: 20.6, y: 9))
                path.addLine(to: CGPoint(x: 20.6, y: 16.5))
                path.addQuadCurve(to: CGPoint(x: 16.5, y: 20.6), control: CGPoint(x: 20.6, y: 20.6))
                path.addLine(to: CGPoint(x: 7.5, y: 20.6))
                path.addQuadCurve(to: CGPoint(x: 3.4, y: 16.5), control: CGPoint(x: 3.4, y: 20.6))
                path.closeSubpath()
                path.move(to: CGPoint(x: 9.5, y: 16.5))
                path.addLine(to: CGPoint(x: 14.5, y: 16.5))
            case .chat:
                path.move(to: CGPoint(x: 12, y: 3.5))
                path.addCurve(to: CGPoint(x: 21.3, y: 11.5), control1: CGPoint(x: 18, y: 3.5), control2: CGPoint(x: 21.3, y: 6.8))
                path.addCurve(to: CGPoint(x: 9, y: 19.3), control1: CGPoint(x: 21.3, y: 17.4), control2: CGPoint(x: 15.7, y: 20.6))
                path.addQuadCurve(to: CGPoint(x: 4.1, y: 20.8), control: CGPoint(x: 6.3, y: 20.8))
                path.addQuadCurve(to: CGPoint(x: 4.6, y: 16.6), control: CGPoint(x: 5, y: 18))
                path.addCurve(to: CGPoint(x: 12, y: 3.5), control1: CGPoint(x: 0.6, y: 11.8), control2: CGPoint(x: 3, y: 3.5))
                path.closeSubpath()
                path.move(to: CGPoint(x: 9, y: 11.6))
                path.addLine(to: CGPoint(x: 15, y: 11.6))
            case .tasks:
                path.addRoundedRect(in: CGRect(x: 3.5, y: 3, width: 17, height: 18), cornerSize: CGSize(width: 5, height: 5))
                path.move(to: CGPoint(x: 8.1, y: 12.1))
                path.addLine(to: CGPoint(x: 10.8, y: 14.8))
                path.addLine(to: CGPoint(x: 16.2, y: 9.2))
            }
        }
        .stroke(style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round))
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

struct HomeNavigation: View {
    let current: HomeDestination
    let waiting: Int
    let compact: Bool
    let select: (HomeDestination) -> Void
    @Environment(\.channelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 0) {
            ForEach(HomeDestination.allCases, id: \.self) { destination in
                let active = current == destination
                let count = destination == .tasks ? waiting : 0
                Button { select(destination) } label: {
                    DestinationIcon(destination: destination)
                        .foregroundStyle(active ? QuietStyle.accent(accent) : Theme.textPrimary)
                        .overlay(alignment: .topTrailing) {
                            if count > 0 {
                                Circle().fill(Theme.textPrimary).frame(width: 6, height: 6)
                                    .offset(x: 3, y: -2)
                            }
                        }
                        .frame(minWidth: FloatingButtonMetrics.diameter, maxWidth: compact ? FloatingButtonMetrics.diameter : .infinity,
                               minHeight: compact ? FloatingButtonMetrics.diameter : BottomBarMetrics.inner)
                        .background {
                            if active {
                                Capsule().fill(Theme.surfaceRaised)
                                    .padding(compact ? Theme.Space.xs : 0)
                                    .matchedGeometryEffect(id: "current", in: highlight)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(destination.rawValue)
                .accessibilityValue(count > 0 ? "\(count) need input" : "")
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(destination.rawValue) }
            }
        }
        .animation(reduceMotion ? nil : Theme.Motion.quick, value: current)
        .padding(compact ? 0 : BottomBarMetrics.inset)
        .floatingSurface(in: Capsule())
        .padding(.horizontal, compact ? 0 : BottomBarMetrics.side)
        .padding(.bottom, compact ? 0 : Theme.Space.xs)
        .accessibilityElement(children: .contain)
    }
}
#endif
