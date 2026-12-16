import SwiftUI

#if DEBUG && targetEnvironment(simulator)
/// The geometry probe of the UI tests (docs/design/ui-verification-2026-12-11.md section 1c).
/// `.uiProbe("id")` records the view's frame in global space into the motion trace each time it
/// changes, and with `text: true` also the first and last text baseline, which the accessibility
/// frames do not carry. Test mode with a trace case only.
private struct UIProbeFrame: ViewModifier {
    var id: String

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            guard MotionTrace.isOn else { return }
            MotionTrace.event("probe", ["id": id, "x": frame.minX, "y": frame.minY,
                                        "w": frame.width, "h": frame.height])
        }
    }
}

/// Reads the baselines through an alignment guide that returns the value it was given, so the
/// layout does not change.
private struct UIProbeBaseline: ViewModifier {
    var id: String

    func body(content: Content) -> some View {
        content.alignmentGuide(.firstTextBaseline) { dimensions in
            // Layout runs on the main thread.
            MainActor.assumeIsolated {
                MotionTrace.event("baseline", ["id": id, "first": dimensions[.firstTextBaseline],
                                               "last": dimensions[.lastTextBaseline]])
            }
            return dimensions[.firstTextBaseline]
        }
    }
}

extension View {
    /// Records this view's frame (and, for text, its baselines) in the motion trace.
    @ViewBuilder func uiProbe(_ id: String, text: Bool = false) -> some View {
        if text {
            modifier(UIProbeFrame(id: id)).modifier(UIProbeBaseline(id: id))
        } else {
            modifier(UIProbeFrame(id: id))
        }
    }
}

/// The element a UI test reads to find the trace: `debug.trace`, its value a JSON string with the
/// file's `path`, the number of `lines` written so far and the `case`. It sits in its own window of
/// 1 by 1 pt, below the app's, like `debug.state`.
enum TraceElement {
    @MainActor private static var window: UIWindow?

    @MainActor static func install() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 202, width: 1, height: 1)
        window.windowLevel = UIWindow.Level(rawValue: -1)
        window.isUserInteractionEnabled = false
        let controller = UIViewController()
        controller.view = TraceElementView(frame: window.bounds)
        window.rootViewController = controller
        window.isHidden = false
        self.window = window
    }
}

private final class TraceElementView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityIdentifier = "debug.trace"
    }

    required init?(coder: NSCoder) { nil }

    override var accessibilityValue: String? {
        get {
            MainActor.assumeIsolated {
                let trace = MotionTrace.shared
                let value: [String: Any] = ["path": trace.path ?? "", "lines": trace.lines,
                                            "case": MotionTrace.caseName ?? ""]
                let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
                return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            }
        }
        set {}
    }
}
#else
extension View {
    /// Nothing outside the simulator's test mode.
    @inline(__always) func uiProbe(_ id: String, text: Bool = false) -> Self { self }
}
#endif
