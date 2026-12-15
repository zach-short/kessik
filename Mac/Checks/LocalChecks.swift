import AppKit
import SwiftUI

/// Send only synthetic examples. Never request access to another app.
@main @MainActor struct LocalChecks {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                let sample = FindSession()
                sample.load(FindWindow.sampleImage()!)
                sample.query = "How do I temporarily stop the current job?"
                for _ in 0..<600 where !sample.canAsk { try await Task.sleep(for: .milliseconds(100)) }
                guard sample.canAsk else { throw MiniLink.Failure.unavailable }
                sample.askMini()
                for _ in 0..<200 where sample.asking { try await Task.sleep(for: .milliseconds(100)) }
                guard sample.current?.text.localizedCaseInsensitiveContains("pause task") == true else {
                    print("Sample question failed. \(sample.feedback)")
                    exit(1)
                }
                print("Qwen identified Pause task from a paraphrase.")
                let test = ClickTest()
                let view = NSHostingView(rootView: ClickWindow(meter: test))
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
                window.contentView = view
                window.orderFrontRegardless()
                window.display()
                try await Task.sleep(for: .milliseconds(300))
                test.start(.rule)
                for _ in 0..<100 {
                    try await Task.sleep(for: .milliseconds(100))
                    if (test.scores[.rule]?.hits ?? 0) >= 5 || test.active == nil { break }
                }
                let score = test.scores[.rule]
                let success = (score?.hits ?? 0) >= 5 && score?.misses == 0
                print("Window check hits \(score?.hits ?? 0), misses \(score?.misses ?? 0). \(test.message)")
                test.stop()
                guard test.active == nil && test.scores[.rule] == nil && success else { exit(1) }
                print("Verified grid clicks and cancellation.")
                exit(0)
            } catch {
                print("Local checks failed.")
                exit(1)
            }
        }
        app.run()
    }
}
