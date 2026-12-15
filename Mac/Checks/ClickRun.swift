import AppKit

// The exact same board and capture path as the preview. Only the window layout differs.
@main @MainActor struct ClickRun {
    static let test = ClickTest()
    static var window: NSWindow!
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            let mode: ClickMode = CommandLine.arguments.contains("rule") ? .rule : .model
            let rect = CGRect(x: 24, y: 80, width: 384, height: 384)
            window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = test.board(mode)
            window.orderFrontRegardless()
            window.display()
            try? await Task.sleep(for: .milliseconds(400))
            test.finished = { mode, result, complete in
                let record: [String: Any] = ["mode": mode.kind, "complete": complete, "hits": result.hits,
                    "misses": result.misses, "average_ms": result.average, "local_replies": result.requests,
                    "times_ms": result.times, "message": test.message]
                print(String(data: try! JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]),
                             encoding: .utf8)!)
                exit(complete && result.hits > 0 && result.misses == 0 ? 0 : 1)
            }
            test.start(mode)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(9))
                if test.scores[mode]?.hits == 0 {
                    test.stop(reason: "No verified click in nine seconds")
                }
            }
        }
        app.run()
    }
}
