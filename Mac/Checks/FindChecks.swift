import AppKit
import ScreenCaptureKit
import SwiftUI

@MainActor
enum FindChecks {
    static func settle(_ session: FindSession) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(60))
        while session.phase == .reading || session.phase == .capturing {
            precondition(clock.now < deadline, "Image read timed out")
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    static func render(_ session: FindSession, width: CGFloat, height: CGFloat, name: String) throws {
        let view = NSHostingView(rootView: FindWindow(session: session).frame(width: width, height: height))
        view.frame = NSRect(x: 0, y: 0, width: width, height: height)
        view.appearance = NSAppearance(named: name == "empty" ? .aqua : .darkAqua)
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/find-\(name).png"))
    }

    static func run() async throws {
        let clicks = ClickWindow()
        let hosting = NSHostingView(rootView: clicks)
        hosting.frame = NSRect(origin: .zero, size: hosting.fittingSize)
        hosting.layoutSubtreeIfNeeded()
        let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)!
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/clicks.png"))
        let image = FindWindow.sampleImage()!
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/find-source.png"))
        let session = FindSession()
        try render(FindSession(), width: 620, height: 430, name: "empty")
        session.query = "Show me pause task"
        session.load(image)
        try await settle(session)
        precondition(session.phase == .ready && session.current?.text.lowercased().contains("pause task") == true)
        session.query = "where is kessik?"
        precondition(session.hits.count >= 2)
        precondition(session.canAsk && !session.asking)
        precondition(session.miniLines.count <= 80 && session.miniLines.map(\.text).joined().unicodeScalars.count <= 4800)
        let last = session.hits.count - 1
        session.move(-1)
        precondition(session.selection == last)
        session.move(1)
        precondition(session.selection == 0)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let text = session.current!.text
        session.copyLine(to: board)
        precondition(board.string(forType: .string) == text)
        session.query = "this line is absent"
        session.copyLine(to: board)
        precondition(board.string(forType: .string) == text && session.current == nil)
        session.query = "Show me pause task"
        try render(session, width: 920, height: 720, name: "result")
        let small = FindSession()
        small.load(image)
        small.query = "kessik"
        try await settle(small)
        try render(small, width: 620, height: 430, name: "small")
        session.clear()
        precondition(session.query.isEmpty && session.snapshot == nil && session.current == nil)

        let gate = DispatchSemaphore(value: 0)
        let (started, signal) = AsyncStream<Void>.makeStream()
        let slow = FindSession { _ in
            signal.yield(())
            gate.wait()
            return [WindowLine(text: "old", box: .zero)]
        }
        slow.load(image)
        for await _ in started { break }
        slow.clear()
        gate.signal()
        try await Task.sleep(for: .milliseconds(50))
        precondition(slow.phase == .empty && slow.snapshot == nil && slow.hits.isEmpty)
        let broken = FindSession { _ in throw CocoaError(.fileReadUnknown) }
        broken.load(image)
        try await settle(broken)
        guard case .failed = broken.phase, broken.snapshot == nil else { fatalError("Missing failure") }
        print("Sample image, search, navigation, private test clipboard, cancellation and failure passed.")
        if CommandLine.arguments.contains("--capture-own-window") {
            try await checkCapture()
            try await checkKeyboard(image)
        }
    }

    private static func checkKeyboard(_ image: CGImage) async throws {
        let session = FindSession()
        let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 780, height: 540),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: FindWindow(session: session))
        window.makeKeyAndOrderFront(nil)
        session.load(image)
        session.query = "kessik"
        try await settle(session)
        try await Task.sleep(for: .milliseconds(100))
        precondition(session.hits.count > 1 && session.selection == 0)
        for backwards in [false, true] {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: backwards ? [.command, .shift] : [.command], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: backwards ? "G" : "g",
                charactersIgnoringModifiers: backwards ? "G" : "g", isARepeat: false, keyCode: 5)!
            precondition(window.performKeyEquivalent(with: event), "Missing shortcut, backwards = \(backwards)")
            let expected = backwards ? 0 : 1
            for _ in 0..<50 where session.selection != expected {
                try await Task.sleep(for: .milliseconds(20))
            }
            precondition(session.selection == expected, "Expected \(expected), got \(session.selection)")
        }
        print("Command-G and Shift-Command-G passed in the search window.")
    }

    private static func checkCapture() async throws {
        // Only this process and this window. Never enumerate other applications for the check.
        let rect = NSRect(x: 80, y: 80, width: 600, height: 210)
        let window = NSWindow(contentRect: rect, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let label = NSTextField(labelWithString: "Review calendar changes")
        label.font = .systemFont(ofSize: 36)
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: 40, y: 60))
        window.contentView!.addSubview(label)
        window.orderFrontRegardless()
        window.display()
        try await Task.sleep(for: .milliseconds(200))
        let available = try await SCShareableContent.currentProcess
        let own = available.windows.first { Int($0.windowID) == window.windowNumber }
        guard let own else { fatalError("Missing test window") }
        let session = FindSession()
        let filter = SCContentFilter(desktopIndependentWindow: own)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        for title in ["Review calendar changes", "Compare branches", "Open build report"] {
            label.stringValue = title
            window.display()
            try await Task.sleep(for: .milliseconds(100))
            session.query = "show me " + title.split(separator: " ").last!
            let start = ContinuousClock.now
            session.capture(filter)
            try await settle(session)
            precondition(session.current?.text == title, "Window recognition failed: \(session.phase)")
            session.copyLine(to: board)
            precondition(board.string(forType: .string) == title && session.feedback == "Copied")
            print("Test window capture through verified copy, including 10 ms polling: \(start.duration(to: .now))")
            session.clear()
        }
        print("ScreenCaptureKit to selected result passed for a live test window.")
    }
}
