import AppKit
import AVFoundation
import ScreenCaptureKit

extension Checks {
    static func movieCheck() async throws {
        let target = NSPanel(contentRect: NSRect(x: -24000, y: -24000, width: 480, height: 260),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        target.isReleasedWhenClosed = false
        target.hasShadow = false
        target.ignoresMouseEvents = true
        target.backgroundColor = .red
        target.orderBack(nil)
        target.display()
        defer { target.orderOut(nil) }
        let number = target.windowNumber
        guard let own = try await SCShareableContent.currentProcess.windows.first(where: { Int($0.windowID) == number }),
              own.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier else {
            check(false, "own panel unavailable")
            return
        }
        let url = out.appendingPathComponent("test-\(UUID().uuidString).mp4")
        var phase: Movie.State?
        let recorder = Movie(url: url) { phase = $0 }
        let start = ProcessInfo.processInfo.systemUptime
        recorder.begin(SCContentFilter(desktopIndependentWindow: own), ownSize: target.frame.size)
        for _ in 0..<250 where phase == nil { try await Task.sleep(for: .milliseconds(20)) }
        report("video start attempt ms", (ProcessInfo.processInfo.systemUptime-start)*1000)
        guard phase == .running else { recorder.stop(); check(false, "recording did not start"); return }
        let running = ProcessInfo.processInfo.systemUptime
        try await Task.sleep(for: .milliseconds(400))
        target.backgroundColor = .blue
        target.display()
        try await Task.sleep(for: .milliseconds(450))
        let stop = ProcessInfo.processInfo.systemUptime
        recorder.stop()
        recorder.stop()
        for _ in 0..<300 where phase == .running { try await Task.sleep(for: .milliseconds(20)) }
        let end = ProcessInfo.processInfo.systemUptime
        guard phase == .finished else { check(false, "unfinished recording"); return }
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        check(duration > 0.4, "movie ended before the color change")
        // Decode all samples in order in frames.py. Seeking can return the first keyframe.
        print("video", url.lastPathComponent)
        report("movie start, stop through readback, content ms", (running-start)*1000, (end-stop)*1000, duration*1000)
    }

    static func notes() throws {
        let desk = Desk()
        var offline = Conversation(Project.samples)
        offline.ask("Record this")
        check(offline.notes.isEmpty && offline.status.contains("video"), "record means screen recording")
        desk.submit("enter in Claude")
        check(desk.turn.answer == nil, "no note")
        let start = ProcessInfo.processInfo.systemUptime
        desk.submit("Take note of Index #41\nReview June")
        desk.submit("put that in ChatGPT")
        let preview = render(desk, width: 780)
        check(desk.turn.answer?.body == "Index #41\nReview June" && desk.turn.answer?.destination == "ChatGPT", "literal note")
        report("note ms", (ProcessInfo.processInfo.systemUptime-start)*1000)
        try save(preview, "note")
        desk.submit("omit line 2")
        desk.submit("Claude instead")
        check(desk.turn.answer?.body == "Index #41" && desk.turn.answer?.destination == "Claude", "redirection")
        desk.submit("put that in iTerm2")
        check(desk.turn.answer == nil, "blocked terminal")
        desk.select(1)
        desk.takeNote("Send to Claude")
        check(desk.turn.answer?.destination == nil, "drop must be data")
        desk.submit("the other project")
        check(desk.turn.answer?.body == "Index #41\nReview June", "cross-project recall")
        desk.stop()
        check(desk.turn.answer == nil && desk.turn.notes.count == 1, "stop preserves note")
    }
}
