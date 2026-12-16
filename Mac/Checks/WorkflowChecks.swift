import SwiftUI
import AppKit

@main @MainActor struct WorkflowChecks {
    static let fm = FileManager.default
    nonisolated static let goal = "Keep a search filter after reopening the app. Clear it only when I choose Reset."
    static let helper = URL(fileURLWithPath: "build/test-review")
    static let live = CommandLine.arguments.contains("--live")

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task {
            do {
                try await run()
                print("Workflow checks complete.")
                exit(0)
            } catch {
                print("Workflow check failed: \(error)")
                exit(1)
            }
        }
        app.run()
    }

    static func render(_ store: Workspace, _ name: String, small: Bool = false) throws {
        let size = small ? NSSize(width: 850, height: 590) : NSSize(width: 1060, height: 728)
        let view = NSHostingView(rootView: WorkflowDesk(store: store).frame(width: size.width, height: size.height)
            .environment(\.colorScheme, small ? .light : .dark))
        view.frame = NSRect(origin: .zero, size: size)
        view.appearance = NSAppearance(named: small ? .aqua : .darkAqua)
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/workflow-\(name).png"))
    }

    static func settle(_ store: Workspace) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(130))
        while store.busy {
            precondition(ContinuousClock.now < deadline)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    static func runHelper(_ executable: URL, _ input: String) throws -> Int32 {
        let process = Process()
        process.executableURL = executable
        let pipe = Pipe()
        process.standardInput = pipe
        try process.run()
        pipe.fileHandleForWriting.write(Data((input + "\n").utf8))
        try pipe.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus
    }

    static func checkWindow(_ store: Workspace) async throws {
        let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 1060, height: 728),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WorkflowDesk(store: store))
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))
        let original = store.current!
        func key(_ value: String, code: UInt16) -> Bool {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: [.command], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: value,
                charactersIgnoringModifiers: value, isARepeat: false, keyCode: code)!
            return window.performKeyEquivalent(with: event)
        }
        let content = window.contentView!
        let screen = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
        content.cacheDisplay(in: content.bounds, to: screen)
        try screen.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/workflow-window.png"))
        guard key("k", code: 40) else { throw WorkflowError.unavailable }
        for _ in 0..<100 where window.attachedSheet == nil {
            try await Task.sleep(for: .milliseconds(30))
        }
        try await Task.sleep(for: .milliseconds(350))
        guard let sheet = window.attachedSheet?.contentView, store.review?.workflow == original else {
            print("Missing sheet", window.attachedSheet == nil, "review", store.review != nil, "notice", store.notice ?? "none")
            throw WorkflowError.invalid
        }
        let rep = sheet.bitmapImageRepForCachingDisplay(in: sheet.bounds)!
        sheet.cacheDisplay(in: sheet.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/workflow-review.png"))
        store.review = nil
        for _ in 0..<100 where window.attachedSheet != nil {
            try await Task.sleep(for: .milliseconds(30))
        }
        try await Task.sleep(for: .milliseconds(200))
        guard key("n", code: 45) else { throw WorkflowError.unavailable }
        try await Task.sleep(for: .milliseconds(200))
        for _ in 0..<100 where store.current?.id == original.id {
            try await Task.sleep(for: .milliseconds(30))
        }
        guard store.current?.id != original.id, store.current?.request == "",
              store.current?.destination == original.destination else { throw WorkflowError.invalid }
        store.select(original.id)
        print("Native review and new workflow shortcuts passed.")
    }

    static func run() async throws {
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString).resolvingSymlinksInPath()
        defer { try? fm.removeItem(at: root) }
        let dir = root.appending(path: "Notebook")
        let bin = dir.appending(path: "TestBin")
        try fm.createDirectory(at: bin, withIntermediateDirectories: true)
        let paired = Workspace(file: root.appending(path: "paired/pending.json"), mini: { message in
            switch message {
            case .read: return .library(WorkflowLibrary())
            case .save(let library, _): return .saved(library.revision!)
            case .draft: return .answer("Keep the search filter after reopening. Check the Reset button.")
            case .events: return .events([])
            }
        })
        await paired.connect()
        let pairedWork = Workflow(project: try Project(dir), request: goal)
        paired.add(pairedWork)
        paired.draft()
        try await settle(paired)
        for _ in 0..<100 where paired.saving { try await Task.sleep(for: .milliseconds(25)) }
        precondition(paired.connected && !paired.saving && paired.current?.suggestion.isEmpty == false)
        try render(paired, "paired", small: true)
        let file = root.appending(path: "State/workflows.json")
        let receipt = dir.appending(path: "received")
        let marker = dir.appending(path: "wrong")
        let recipient = """
        #!/bin/sh
        test "$#" -eq 1 || exit 2
        printf '%s' "$1" > received
        """
        for name in ["codex", "claude"] {
            let bytes = name == "codex" ? recipient : "#!/bin/sh\ntouch wrong"
            precondition(fm.createFile(atPath: bin.appending(path: name).path, contents: Data(bytes.utf8),
                                       attributes: [.posixPermissions: 0o700]))
        }
        let store = Workspace(file: file)
        try render(store, "empty")
        let start = ContinuousClock.now
        let project = try Project(dir)
        let work = Workflow(project: project)
        store.add(work)
        store.edit(work.id) { $0.request = goal }
        store.beginReview()
        precondition(store.review == nil)
        if live { store.draft() } else {
            store.draft { input in
                precondition(input == goal)
                return "Save the search filter on change. Reopen the app and verify that Reset clears it."
            }
        }
        try await settle(store)
        guard let suggestion = store.current?.suggestion, !suggestion.isEmpty else {
            print(store.notice ?? "Missing suggestion")
            throw WorkflowError.invalid
        }
        print("Draft after \(start.duration(to: .now))\n\(suggestion)")
        precondition(suggestion.localizedCaseInsensitiveContains("filter") && suggestion.localizedCaseInsensitiveContains("reset"))
        store.edit(work.id) { $0.destination = .codex }
        precondition(!store.current!.brief.contains(suggestion))
        store.edit(work.id) { $0.includeSuggestion = true }
        let reopened = Workspace(file: file)
        precondition(reopened.current == store.current)
        reopened.beginReview()
        guard let ticket = reopened.review else { throw WorkflowError.unavailable }
        precondition(ticket.workflow.brief.contains(goal) && ticket.workflow.brief.contains(suggestion))
        let cancel = try ticket.prepare(helper: helper)
        defer { try? fm.removeItem(at: cancel.deletingLastPathComponent()) }
        let status = try runHelper(cancel, "")
        precondition(status == 0 && !fm.fileExists(atPath: receipt.path))
        var delivered = false
        await reopened.openReview(ticket, helper: helper) { exe in
            defer { try? fm.removeItem(at: exe.deletingLastPathComponent()) }
            let status = try runHelper(exe, "send")
            guard status == 0 else { throw WorkflowError.invalid }
            delivered = true
            let replay = try runHelper(exe, "send")
            precondition(replay != 0)
        }
        let received = try String(contentsOf: receipt, encoding: .utf8)
        func matches(_ text: String) -> Bool {
            text == ticket.workflow.brief && !fm.fileExists(atPath: marker.path)
        }
        precondition(delivered && matches(received) && !matches(goal))
        let restored = Workspace(file: file)
        precondition(restored.current?.terminalReview != nil && restored.review == nil)
        print("Exact prompt, recipient, directory, relaunch and missing-suggestion control passed at \(start.duration(to: .now))")
        try render(store, live ? "live" : "result")
        try render(store, "small", small: true)
        if live { return }

        try await checkWindow(store)
        store.draft { _ in throw WorkflowLocal.Failure.unavailable }
        try await settle(store)
        precondition(store.notice != nil && store.current?.suggestion == suggestion)
        try render(store, "failure", small: true)
        store.edit(work.id) { $0.request += "\n'$(touch wrong)'"; $0.instructions = "Preserve existing settings." }
        precondition(store.current?.suggestion == "")
        let fresh = store.current!.fresh()
        precondition(fresh.request.isEmpty && fresh.instructions == store.current?.instructions && fresh.id != work.id)
        let (stream, signal) = AsyncStream<Void>.makeStream()
        store.draft { _ in
            signal.yield(())
            try? await Task.sleep(for: .seconds(1))
            return "late"
        }
        for await _ in stream { break }
        store.cancel()
        try await Task.sleep(for: .milliseconds(50))
        precondition(!store.busy && store.current?.suggestion == "" && store.notice != nil)
        let ref = dir.appending(path: "notes.txt")
        try Data("Review only".utf8).write(to: ref)
        let excerpt = try Excerpt(ref, project: project)
        store.edit(work.id) { $0.excerpt = excerpt }
        store.beginReview()
        guard let stale = store.review else { throw WorkflowError.unavailable }
        try Data("Changed".utf8).write(to: ref)
        do { try stale.check(); preconditionFailure() } catch WorkflowError.stale {}
        store.review = nil
        store.edit(work.id) { $0.excerpt = nil }
        let outside = root.appending(path: "outside")
        try Data("Private".utf8).write(to: outside)
        let link = dir.appending(path: "link")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        do { _ = try Excerpt(link, project: project); preconditionFailure() } catch WorkflowError.attachment {}
        let corrected = "Use a local preference. Check Reset after reopening."
        store.edit(work.id) { $0.suggestion = corrected; $0.includeSuggestion = true }
        store.beginReview()
        guard let edited = store.review else { throw WorkflowError.invalid }
        let correctedReview = try edited.prepare(helper: helper)
        defer { try? fm.removeItem(at: correctedReview.deletingLastPathComponent()) }
        let correctedStatus = try runHelper(correctedReview, "send")
        let correctedText = try String(contentsOf: receipt, encoding: .utf8)
        precondition(correctedStatus == 0 && correctedText.contains(corrected) && !fm.fileExists(atPath: marker.path))
        store.review = nil
        let copy = edited.workflow.localCopy()
        precondition(copy.request == edited.workflow.request && copy.destination == .local && !copy.includeSuggestion)
        store.edit(work.id) { $0.request = "  @agent private"; $0.destination = .claude }
        precondition(store.current?.destination == .local)
        store.edit(work.id) { $0.request = "Explain @agent"; $0.destination = .codex }
        precondition(store.current?.destination == .codex)
        let other = root.appending(path: "Other/Notebook")
        try fm.createDirectory(at: other, withIntermediateDirectories: true)
        store.add(Workflow(project: try Project(other)))
        precondition(store.current?.project != project && store.current?.request == "" && store.current?.destination == .local)
        store.select(work.id)
        store.beginReview()
        guard let original = store.review else { throw WorkflowError.unavailable }
        try fm.moveItem(at: dir, to: root.appending(path: "Old"))
        do { try original.check(); preconditionFailure() } catch WorkflowError.folder {}
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        do { try original.check(); preconditionFailure() } catch WorkflowError.changed {}
        try Data("broken".utf8).write(to: file)
        let corrupt = Workspace(file: file)
        corrupt.add(fresh)
        let bytes = try Data(contentsOf: file)
        precondition(corrupt.locked && bytes == Data("broken".utf8))
        print("Unavailable model, cancellation, attachment, replacement, reuse, isolation and storage checks passed.")
    }
}
