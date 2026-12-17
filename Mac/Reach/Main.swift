import SwiftUI

@MainActor
final class Host: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let desk = Desk()
    let op = OperatorClient()
    var window: NSWindow!
    var panel: NSPanel?
    var voice: Voice { desk.voice }
    var bar: RequestPanel!
    var pinRequest: UUID?
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        desk.configure(["Selection"])
        let root = Workspace(desk: desk) { [weak self] in self?.preparePin() }
        window = NSWindow(contentViewController: NSHostingController(rootView: root))
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.delegate = self
        window.title = "Reach"
        window.setContentSize(NSSize(width: 778, height: 608))
        window.center()
        window.isReleasedWhenClosed = false
        let menu = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: "Quit Reach", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),
                                     ("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = menu
        bar = RequestPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        bar.isReleasedWhenClosed = false
        bar.delegate = self
        bar.level = .floating
        bar.hidesOnDeactivate = false
        bar.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        bar.isOpaque = false
        bar.backgroundColor = .clear
        bar.hasShadow = true
        bar.title = "Ask Reach"
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Reach")
        item.button?.toolTip = "Show or hide Reach"
        item.button?.target = self
        item.button?.action = #selector(toggleBar)
        statusItem = item
        bar.dismiss = { [weak self] in self?.hideBar() }
        voice.focused = { [weak self] in
            guard let bar = self?.bar else { return false }
            return bar.isVisible && bar.isKeyWindow && !bar.isMiniaturized && bar.occlusionState.contains(.visible)
        }
        let content = NSHostingView(rootView: Bar(desk: desk, voice: voice, op: op, workspace: { [weak self] in
            self?.hideBar()
            NSApp.activate()
            self?.window.makeKeyAndOrderFront(nil)
        }, resize: { [weak self] in self?.position($0) }))
        content.sizingOptions = []
        bar.contentView = content
        showBar()
    }

    @objc func toggleBar() {
        if bar.isVisible { hideBar() } else { showBar() }
    }

    func hideBar() {
        desk.dismiss()
        bar.orderOut(nil)
    }

    func showBar() {
        op.prepare()  // Warm the planner while the person starts to speak. Hiding the bar never stops work.
        position(desk.expanded)
        bar.makeKeyAndOrderFront(nil)
        desk.focusID = UUID()
    }

    func position(_ expanded: Bool) {
        guard let frame = (bar.screen ?? NSScreen.main)?.visibleFrame else { return }
        let height: CGFloat = expanded ? 238 : 58
        let width = min(frame.width - 24, 524)
        bar.setFrame(NSRect(x: frame.midX - width / 2, y: frame.maxY - height - 10,
                            width: width, height: height), display: true)
    }

    func windowDidResignKey(_ notification: Notification) {
        if notification.object as? NSWindow === bar {
            voice.stop()
            desk.lostFocus()
        }
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        if notification.object as? NSWindow === bar && voice.active && !voice.focused() { voice.stop() }
    }

    func applicationWillHide(_ notification: Notification) { voice.stop() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showBar()
        return false
    }

    // Keep the chosen app in front while the owner clicks the single pin button.
    func preparePin() {
        guard AXIsProcessTrusted() else {
            desk.message = "No existing Accessibility access. Use snapshots or files."
            return
        }
        panel?.orderOut(nil)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 92),
                            styleMask: [.nonactivatingPanel, .titled, .closable], backing: .buffered, defer: false)
        panel.title = "Select a disposable test window"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = .floating
        panel.center()
        let label = NSTextField(labelWithString: "First switch to the test window for " + desk.project.name + ".")
        label.frame = NSRect(x: 15, y: 54, width: 350, height: 22)
        let button = NSButton(title: "Pin front window", target: self, action: #selector(pin))
        button.frame = NSRect(x: 80, y: 12, width: 220, height: 32)
        panel.contentView?.addSubview(label)
        panel.contentView?.addSubview(button)
        self.panel = panel
        pinRequest = desk.generation
        desk.dismissPanel = { [weak self] in
            self?.panel?.orderOut(nil)
            self?.pinRequest = nil
        }
        panel.orderFront(nil)
    }

    @objc func pin() {
        guard pinRequest == desk.generation, panel?.isVisible == true else { return }
        desk.invalidate()
        guard let binding = Pin.front() else {
            desk.message = "Could not identify a supported test window."
            return
        }
        desk.pins[desk.project.id, default: [:]][binding.app] = binding
        desk.message = "Pinned \(binding.app.rawValue) / \(binding.title)"
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        voice.stop()
        desk.stop()
        desk.handoff?.close()
        guard desk.movie != nil else { return true }
        Task {
            while desk.movie != nil { try? await Task.sleep(for: .milliseconds(30)) }
            window.close()
        }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        op.shutdown()
        voice.stop()
        desk.stop()
        desk.handoff?.close()
        guard desk.movie != nil else { return .terminateNow }
        Task {
            while desk.movie != nil { try? await Task.sleep(for: .milliseconds(30)) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

#if !CHECK
@main
struct Reach {
    @MainActor static func main() {
        let args = CommandLine.arguments.dropFirst()
        if args.first == "--handoff-preview" {
            let session = TestHandoff()
            do {
                try session.start(previewOnly: true) { _ in }
                session.helper.waitUntilExit()
                exit(session.helper.terminationStatus)
            } catch { exit(1) }
        }
        if args.first == "--access" {
            print(AXIsProcessTrusted() ? "Window pins available to this process." : "No existing Accessibility access for this process.")
            return
        }
        if args.first == "--json" {
            do { try Replay.run() }
            catch {
                fputs("Invalid test input. Check the project names, requests and size.\n", stderr)
                exit(2)
            }
            return
        }
        if let first = args.first, !first.hasPrefix("-") {
            var turn = Conversation(Project.samples)
            for query in args {
                turn.ask(query)
                print(turn.project.name, turn.status, turn.answer?.destination ?? "")
                print(turn.answer?.body ?? turn.choices.joined(separator: "\n"))
            }
            return
        }
        let app = NSApplication.shared
        let host = Host()
        app.setActivationPolicy(.regular)
        app.delegate = host
        withExtendedLifetime(host) { app.run() }
    }
}
#endif
