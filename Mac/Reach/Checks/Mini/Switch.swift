import SwiftUI

// The only possible activation target in this build is a disposable test app.
@main @MainActor struct SwitchCheck {
    static func expect(_ ok: Bool, _ label: String) {
        guard ok else { print("MISS", label); exit(1) }
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        if Bundle.main.bundleIdentifier == ChromeSwitch.bundle {
            let window = NSWindow(contentRect: NSRect(x: 100, y: 150, width: 380, height: 120),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Disposable Reach destination"
            window.makeKeyAndOrderFront(nil)
            FileHandle.standardInput.readabilityHandler = { _ in exit(0) }
            withExtendedLifetime(window) { app.run() }
            return
        }
        expect(ChromeSwitch.bundle == "local.kessik.reach.switchfixture", "test target")
        let host = Host()
        app.delegate = host
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            let desk = host.desk
            let bar = host.bar!
            let child = Process()
            let pipe = Pipe()
            child.standardInput = pipe
            child.executableURL = Bundle.main.bundleURL.deletingLastPathComponent()
                .appendingPathComponent("Fixture.app/Contents/MacOS/Fixture")
            do { try child.run() } catch { print(error); exit(1) }
            for _ in 0..<100 {
                if ChromeSwitch.candidates.count == 1 { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard let target = ChromeSwitch.candidates.first, target.processIdentifier == child.processIdentifier else {
                print("MISS fixture identity"); exit(1)
            }
            // Finish both app launches before taking focus and submitting a request.
            try? await Task.sleep(for: .milliseconds(900))
            // Request the same foreground app transition as a Dock click.
            let launch = Process()
            launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            launch.arguments = [Bundle.main.bundleURL.path]
            do { try launch.run() } catch { print(error); exit(1) }
            for _ in 0..<100 {
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() &&
                    NSApp.isActive && !target.isActive { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            host.showBar()
            try? await Task.sleep(for: .milliseconds(250))
            expect(bar.isKeyWindow && NSApp.isActive && !target.isActive &&
                   NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid(), "initial focus")
            expect(ChromeSwitch.proposal([]).target == nil, "missing")
            expect(ChromeSwitch.proposal([target, target]).target == nil, "duplicate")
            desk.expanded = true
            desk.submit("Bring the Chrome window with my work forward")
            expect(desk.chromeSwitch == nil, "window request")
            desk.submit("Bring Chrome forward")
            expect(desk.chromeSwitch?.target == target && desk.sourceLabel == "Google Chrome", "proposal")
            let old = desk.generation
            desk.input = "wait"
            desk.input = ""
            desk.switchToChrome(target, request: old)
            expect(desk.chromeSwitch == nil && !target.isActive, "edited")
            desk.submit("Bring Chrome forward")
            desk.lostFocus()
            expect(desk.chromeSwitch == nil, "lost focus")
            desk.submit("Bring Chrome forward")
            desk.interrupt()
            expect(desk.chromeSwitch == nil, "stopped")
            desk.submit("Bring Chrome forward")
            desk.switchToChrome(target, request: old)
            expect(desk.chromeSwitch?.target == target && !target.isActive, "late button")
            print("Missing, duplicate, specific window, edit, focus loss, Stop and stale click passed")
            try? await Task.sleep(for: .milliseconds(250))
            print("Before confirmation, active, key, target active, request", app.isActive, bar.isKeyWindow,
                  target.isActive, desk.chromeSwitch?.target == target)
            let view = bar.contentView!
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to:
                URL(fileURLWithPath: "build/91503/mini/switch.png"))
            expect(!target.isActive, "no implicit activation")
            desk.switchToChrome(target, request: desk.generation)
            for _ in 0..<80 {
                if !bar.isVisible { break }
                try? await Task.sleep(for: .milliseconds(20))
            }
            print(desk.chromeSwitch?.detail ?? "No switch result", app.isActive, bar.isKeyWindow, target.isActive)
            expect(NSWorkspace.shared.frontmostApplication?.processIdentifier == child.processIdentifier &&
                   target.isActive && !bar.isVisible, "foreground and dismissal")
            expect(!desk.expanded && desk.chromeSwitch?.detail == "Verified that Chrome was in front.", "past result")
            print("Disposable foreground PID verified. Bar dismissed.")
            try? pipe.fileHandleForWriting.close()
            exit(0)
        }
        withExtendedLifetime(host) { app.run() }
    }
}
