import SwiftUI

// Drive only this process's own panel and the app's disposable offline helper.
// No keystrokes are posted to the system and no desktop pixels are read.
@main @MainActor struct LiveCheck {
    static func now() -> Double { ProcessInfo.processInfo.systemUptime * 1000 }
    static func expect(_ value: Bool, _ label: String) {
        if !value { print("MISS", label); exit(1) }
    }
    static func checkPointer(_ bar: RequestPanel) {
        guard let view = bar.contentView else { exit(1) }
        view.layoutSubtreeIfNeeded()
        var hits = 0
        for y in stride(from: 6, to: Int(view.bounds.height), by: 12) {
            for x in stride(from: 8, to: Int(view.bounds.width), by: 12) {
                if view.hitTest(NSPoint(x: x, y: y)) != nil { hits += 1 }
            }
        }
        expect(hits > 0, "pointer hit testing")
        print("panel hits", hits)
    }
    static func main() {
        let app = NSApplication.shared
        let host = Host()
        app.setActivationPolicy(.accessory)
        app.delegate = host
        Task { @MainActor in
            try await Task.sleep(for: .milliseconds(450))
            guard let bar = host.bar, let frame = bar.screen?.visibleFrame else { exit(1) }
            let desk = host.desk
            expect(bar.isVisible && abs(bar.frame.midX-frame.midX) < 2 && bar.frame.height == 58, "initial panel")
            print("visible, key, focused", bar.isVisible, bar.isKeyWindow, desk.voice.focused())
            checkPointer(bar)
            host.toggleBar()
            expect(!bar.isVisible, "dismiss")
            host.toggleBar()
            try await Task.sleep(for: .milliseconds(120))
            expect(bar.isVisible, "summon")
            checkPointer(bar)
            let start = now()
            desk.expanded = true
            desk.submit("What happened here?")
            let feedback = now()
            desk.useSelection("Error: listen EADDRINUSE port 7321")
            let diagnosed = now()
            expect(desk.topic?.code == "EADDRINUSE", "selected error")
            desk.submit("Draft for Claude")
            desk.submit("Actually, put it in ChatGPT instead.")
            desk.submit("Make that shorter.")
            expect(desk.turn.review?.destination == .gpt && desk.turn.answer?.brief == true, "corrected preview")
            let review = now()
            desk.openHandoff(topic: desk.topic)
            guard let session = desk.handoff else { print("MISS launch"); exit(1) }
            let args = session.helper.arguments ?? []
            expect(!args.joined().contains("7321") && Array(args.suffix(3)) == ["EADDRINUSE", "ChatGPT", "brief"], "topic boundary")
            for _ in 0..<250 {
                if desk.message?.hasPrefix("Checked the local guide") == true || desk.handoff == nil { break }
                try await Task.sleep(for: .milliseconds(40))
            }
            print("request to feedback, diagnosis, corrected preview, Chrome readback ms", feedback-start, diagnosed-start, review-start, now()-start)
            print("expanded height", bar.frame.height)
            checkPointer(bar)
            expect(bar.frame.height == 238, "expanded height")
            expect(desk.message?.hasPrefix("Checked the local guide") == true, "reference readback")
            let stop = now()
            desk.interrupt()
            expect(desk.turn.review == nil, "stop")
            let invalidated = now()
            for _ in 0..<125 {
                if desk.handoff == nil { break }
                try await Task.sleep(for: .milliseconds(40))
            }
            expect(desk.handoff == nil && desk.message == nil, "canceled reference")
            print("Stop to invalidation and helper exit ms", invalidated-stop, now()-stop)
            desk.submit("Continue where we left off")
            expect(desk.turn.review?.destination == .gpt && desk.handoff == nil, "no implicit relaunch")
            host.hideBar()
            expect(!bar.isVisible, "dismiss after resume")
            print("Live panel and packaged helper passed")
            exit(0)
        }
        withExtendedLifetime(host) { app.run() }
    }
}
