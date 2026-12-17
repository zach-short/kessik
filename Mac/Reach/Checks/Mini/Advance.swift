import SwiftUI

@main @MainActor struct Advance {
    static func expect(_ condition: Bool, _ detail: String) {
        guard condition else { print("MISS", detail); exit(1) }
    }

    static func selection() async {
        // Synthetic handles only. No AX attributes or other applications are read.
        let owner = AXUIElementCreateApplication(getpid())
        let other = AXUIElementCreateSystemWide()
        let range = CFRange(location: 2, length: 5)
        let anchor = SelectionAnchor(pid: getpid(), window: owner, control: owner, title: "Test", range: range)
        let first = anchor.sample(matching: nil) { "error" }!
        for stale in [
            SelectionAnchor(pid: getpid(), window: other, control: owner, title: "Test", range: range),
            SelectionAnchor(pid: getpid(), window: owner, control: other, title: "Test", range: range),
            SelectionAnchor(pid: getpid(), window: owner, control: owner, title: "Other", range: range),
            SelectionAnchor(pid: getpid(), window: owner, control: owner, title: "Test", range: CFRange(location: 3, length: 5))
        ] {
            expect(stale.sample(matching: first) { fatalError("Read a replacement") } == nil, "identity")
        }
        let task = Task { @MainActor in
            anchor.sample(matching: first) { fatalError("Read after Stop") }
        }
        task.cancel()
        expect(await task.value == nil, "cancel")
        expect(anchor.sample(matching: first) { "other" } == nil, "same size change")
        expect(anchor.sample(matching: first) { "error" }?.text == "error", "same selection")
        expect(!SelectedText.allowed(.terminal, role: "AXTextArea", subrole: "AXSecureTextField"), "secure")
        expect(!SelectedText.allowed(.browser, role: "AXTextField", subrole: nil), "input")
        expect(!SelectedText.allowed(.claude, role: "AXTextArea", subrole: nil), "chat")
        print("Selection identity, cancellation, changed text and restricted roles passed")
    }

    static func main() {
        let app = NSApplication.shared
        let host = Host()
        app.setActivationPolicy(.accessory)
        app.delegate = host
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            await selection()
            let desk = host.desk
            desk.expanded = true
            desk.useSelection("Error: listen EADDRINUSE port 7321")
            desk.submit("Draft for Claude")
            let original = desk.turn.answer
            let id = desk.generation
            let tentative = Voice.interpretation("Actually, put it in ChatGPT instead.", desk: desk)
            expect(tentative?.contains("ChatGPT") == true, "tentative redirect")
            expect(Voice.interpretation("Stop", desk: desk) == nil, "interim stop")
            expect(Voice.interpretation("record this", desk: desk) == nil, "interim capture")
            expect(original == desk.turn.answer && desk.generation == id && desk.handoff == nil, "no action")
            print("Synthetic voice correction preview left conversation and actions unchanged")
            desk.submit("Actually, put it in ChatGPT instead.")
            desk.submit("Make that shorter.")
            try? await Task.sleep(for: .milliseconds(1200))
            expect(desk.handoff == nil, "no automatic browser")
            let start = ProcessInfo.processInfo.systemUptime
            desk.openHandoff(topic: desk.topic)
            guard let session = desk.handoff else { exit(1) }
            expect(session.helper.arguments?.last == "--standby", "no warm handoff")
            expect(desk.message?.contains("ChatGPT") == true && desk.message?.contains("EADDRINUSE") == true,
                   "proposed source and target")
            for _ in 0..<300 {
                if desk.message?.hasPrefix("Checked the local guide") == true { break }
                try? await Task.sleep(for: .milliseconds(40))
            }
            expect(desk.message?.hasPrefix("Checked the local guide") == true, "warm guide readback")
            print("Warm panel click to guide readback ms", (ProcessInfo.processInfo.systemUptime-start)*1000)
            desk.input = "new instructions"
            for _ in 0..<125 {
                if desk.handoff == nil { break }
                try? await Task.sleep(for: .milliseconds(40))
            }
            expect(desk.input == "new instructions" && desk.handoff == nil, "takeover")
            host.hideBar()
            print("Warm guide, proposed target and takeover passed")
            exit(0)
        }
        withExtendedLifetime(host) { app.run() }
    }
}
