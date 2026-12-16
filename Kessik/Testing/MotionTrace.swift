#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import QuartzCore

/// The motion trace of the UI tests (docs/design/ui-verification-2026-12-11.md section 1b). While a
/// UI test case runs, one JSON line is appended per display frame to
/// `<app container>/tmp/ui-trace/<case>.jsonl`, with the values the shell and the chat decide with:
///
///     t          wall clock, ms since 1970
///     offset     the page's offset as `TabBarMinimizer` sees it (held at the end)
///     y, content, container, top, bottom
///                the raw inputs of that offset: a pull past the end shows in `y` only, so a recorded
///                trace can be replayed into `TabBarMinimizer.offset(y:content:container:top:bottom:)`
///     user       whether the shell lets that scroll change the bar (`byUser` of `scrolled(to:)`)
///     phase, minimized, drop, keyboard, selection, scrollToCount
///     events     only when something happened since the last frame: `scrollTo` with its `caller`,
///                `minimizer` with the new value, `probe` (see UIProbe.swift)
///
/// On only in the test mode (`-KessikUITest`) with a case name in the launch environment
/// `KESSIK_UI_CASE`; never in a Release build or on a phone, and it writes only inside the app's own
/// container. The test finds the file through the `debug.trace` element (`TraceElement`).
@MainActor
final class MotionTrace {
    static let shared = MotionTrace()

    /// The raw scroll numbers of the selected page.
    struct Geometry: Equatable, Sendable {
        var y: CGFloat
        var content: CGFloat
        var container: CGFloat
        var top: CGFloat
        var bottom: CGFloat
    }

    /// The case name from `KESSIK_UI_CASE`, cleaned to a safe file name, or nil.
    static var caseName: String? {
        guard let raw = ProcessInfo.processInfo.environment["KESSIK_UI_CASE"], !raw.isEmpty else { return nil }
        let clean = String(raw.map { $0.isLetter || $0.isNumber || "._-".contains($0) ? $0 : "_" })
        return String(clean.prefix(80))
    }

    static var isOn: Bool { UITestMode.isOn && caseName != nil }

    // The latest values; the shell and the chat write them, each frame reads them.
    var geometry = Geometry(y: 0, content: 0, container: 0, top: 0, bottom: 0)
    var byUser = false
    var drop: CGFloat = 0

    private(set) var path: String?
    private(set) var lines = 0
    private var handle: FileHandle?
    private var link: CADisplayLink?
    private var pending: [[String: Any]] = []

    /// Starts the display link and opens the file. A second call changes nothing.
    static func start() {
        guard isOn, let name = caseName else { return }
        shared.begin(name)
    }

    /// Notes something that happened. It joins the next frame's line, also when it comes before
    /// `start()`.
    static func event(_ kind: String, _ fields: [String: Any] = [:]) {
        guard isOn else { return }
        shared.pending.append(fields.merging(["e": kind]) { _, new in new })
    }

    /// A programmatic scroll, with the name of the code that asked for it.
    static func scrollTo(caller: String) { event("scrollTo", ["caller": caller]) }

    private func begin(_ name: String) {
        guard link == nil else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ui-trace", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("\(name).jsonl")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        handle = try? FileHandle(forWritingTo: file)
        path = file.path
        // Keep this line long, so scripts/check-public.sh finds this file in a Release build.
        NSLog("MotionTrace: the motion trace is on for this launch and writes to \(file.path)")
        let target = FrameTarget()
        let link = CADisplayLink(target: target, selector: #selector(FrameTarget.tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        TraceElement.install()
    }

    fileprivate func frame() {
        guard let handle else { return }
        let state = DebugState.shared
        func round1(_ value: CGFloat) -> Double { (Double(value) * 10).rounded() / 10 }
        var line: [String: Any] = [
            "t": Int((Date().timeIntervalSince1970 * 1000).rounded()),
            "offset": round1(state.offset),
            "y": round1(geometry.y), "content": round1(geometry.content), "container": round1(geometry.container),
            "top": round1(geometry.top), "bottom": round1(geometry.bottom),
            "user": byUser, "phase": state.phase, "minimized": state.minimized,
            "drop": round1(drop), "keyboard": state.keyboardUp, "selection": state.selection,
            "scrollToCount": state.scrollToCount,
        ]
        if !pending.isEmpty {
            line["events"] = pending
            pending = []
        }
        guard var data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) else { return }
        data.append(0x0A)
        try? handle.write(contentsOf: data)
        lines += 1
    }
}

/// The display link's target: a link keeps a strong reference to it.
private final class FrameTarget: NSObject {
    @objc func tick() {
        MainActor.assumeIsolated { MotionTrace.shared.frame() }
    }
}

/// Keeps what the shell decides with in the trace: the minimizer's changes and the box's drop.
struct MotionTraceHook: ViewModifier {
    var minimized: Bool
    var drop: CGFloat

    func body(content: Content) -> some View {
        content
            .onAppear { MotionTrace.start() }
            .onChange(of: minimized) { _, now in MotionTrace.event("minimizer", ["minimized": now]) }
            .onChange(of: drop, initial: true) { _, now in MotionTrace.shared.drop = now }
    }
}
#endif
