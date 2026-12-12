#if DEBUG && targetEnvironment(simulator)
import SwiftUI

/// What the UI tests read of the shell (docs/design/ui-verification-2026-12-11.md section 3.4):
/// one hidden element, `debug.state`, whose value is a short JSON string. It sits in its own
/// window of 1 by 1 pt, so a test can read it while a sheet or a cover is up. Test mode only.
@MainActor
final class DebugState {
    static let shared = DebugState()

    var minimized = false
    var keyboardUp = false
    var selection = ""
    /// The vertical offset of the selected page, 0 at the top.
    var offset: CGFloat = 0
    var phase = "idle"
    /// How many times the chat moved itself with `scrollTo`.
    var scrollToCount = 0
    /// The open sheet of the shell, or nil.
    var sheet: String?
    private var window: UIWindow?

    var json: String {
        var state: [String: Any] = [
            "minimized": minimized, "keyboardUp": keyboardUp, "selection": selection,
            "offset": Int(offset.rounded()), "phase": phase, "scrollToCount": scrollToCount,
            "sheet": sheet ?? NSNull(), "fixture": UITestMode.fixture?.name ?? "",
        ]
        // `-KessikFixture list` asks for the names.
        if UITestMode.fixtureName == "list" { state["fixtures"] = UITestMode.fixtures.map(\.name) }
        let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    func install() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        // Keep this line long, so scripts/check-public.sh finds this file in a Release build.
        NSLog("KessikFixture: the debug.state element is on for this launch")
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 200, width: 1, height: 1)
        // Below the app's window, so it never draws over a screen. A test reads it there, also
        // under a sheet.
        window.windowLevel = UIWindow.Level(rawValue: -1)
        window.isUserInteractionEnabled = false
        let controller = UIViewController()
        controller.view = DebugStateView(frame: window.bounds)
        window.rootViewController = controller
        window.isHidden = false
        self.window = window
    }
}

/// The element itself. Its value is read at the moment a test asks for it.
private final class DebugStateView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityIdentifier = "debug.state"
    }

    required init?(coder: NSCoder) { nil }

    override var accessibilityValue: String? {
        get { DebugState.shared.json }
        set {}
    }
}

/// Enters the loaded fixture's place in the shell and keeps `DebugState` up to date.
struct UITestShellHook: ViewModifier {
    @Binding var selection: ShellTab
    var minimized: Bool
    var keyboardUp: Bool
    @Environment(ConnectionState.self) private var connection
    @Environment(\.openAgentTarget) private var openTarget
    @State private var entered = false

    func body(content: Content) -> some View {
        content
            .onAppear(perform: enter)
            .onChange(of: selection, initial: true) { _, now in
                DebugState.shared.selection = now.rawValue
                DebugState.shared.offset = 0
            }
            .onChange(of: minimized, initial: true) { _, now in DebugState.shared.minimized = now }
            .onChange(of: keyboardUp, initial: true) { _, now in DebugState.shared.keyboardUp = now }
            // The app's own liveness check sets the status from the link, which has no login.
            // Again and again: that check can run in the same update as this one, where no change
            // is seen.
            .task {
                while !Task.isCancelled, UITestMode.fixture?.connected == true {
                    connection.update(link: .connected, phoneOnline: true)
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
    }

    private func enter() {
        guard UITestMode.isOn, !entered else { return }
        entered = true
        DebugState.shared.install()
        guard let fixture = UITestMode.fixture else { return }
        if let tab = fixture.tab { selection = tab }
        // On the next turn, so a sheet opens from a shell that is on screen.
        if let target = fixture.open { Task { @MainActor in openTarget(target) } }
    }
}
#endif
