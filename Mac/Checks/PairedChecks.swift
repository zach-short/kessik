import AppKit

@main @MainActor
struct PairedChecks {
    enum TestError: Error { case failed(String) }
    static func require(_ ok: Bool, _ name: String) throws {
        if !ok { throw TestError.failed(name) }
    }

    static func settle(_ workspace: Workspace) async throws {
        let end = ContinuousClock.now.advanced(by: .seconds(150))
        while workspace.storageError == nil && (workspace.saving || workspace.busy || workspace.connecting) {
            try require(ContinuousClock.now < end, "timeout")
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        #if PAIRED_PROBE
        let call: MiniCall = { try await PairedLink.call($0) }
        #else
        let service = MiniService(file: root.appending(path: "server.json"), events: root)
        let call: MiniCall = { message in
            if case .draft = message { return .answer("Keep the filter until Reset.") }
            return try await service.respond(message)
        }
        let events = MiniService.latest([
            "job-42-10-100-working-14.json", "job-42-10-101-needs-15.json",
            "job-12-11-end.json", "job-12-11-stop.json", "owner.txt", "job-99-12-unknown.json"])
        try require(events.map(\.id) == [12, 42] && events.map(\.kind) == ["end", "needs"], "event ordering")
        #endif
        let outbox = root.appending(path: "outbox.json")
        let first = Workspace(file: outbox, mini: call)
        await first.connect()
        try require(first.connected && first.workflows.isEmpty, "isolated library")
        let work = Workflow(project: try Project(root))
        first.add(work)
        first.edit(work.id) { $0.request = "Keep my search filter after relaunch. Clear it only when I press Reset." }
        try await settle(first)
        try require(first.connected && !FileManager.default.fileExists(atPath: outbox.path), "server acknowledged save")
        let second = Workspace(file: root.appending(path: "second.json"), mini: call)
        await second.connect()
        try require(second.current == first.current, "restore over a fresh connection")
        let start = ContinuousClock.now
        second.draft()
        try await settle(second)
        guard let answer = second.current?.suggestion, answer.localizedCaseInsensitiveContains("filter"),
              answer.localizedCaseInsensitiveContains("reset"), second.connected else { throw TestError.failed("draft") }
        print("Draft saved after \(start.duration(to: .now)).")
        first.edit(work.id) { $0.request = "Old version must not replace the newer draft." }
        try await settle(first)
        try require(first.conflict && first.locked && FileManager.default.fileExists(atPath: outbox.path), "stale write")
        let retry = Workspace(file: root.appending(path: "retry.json"), mini: call)
        await retry.connect()
        try require(retry.current == second.current, "server still holds the newer draft")
        let lost = Workspace(file: root.appending(path: "lost.json"), mini: { message in
            let result = try await call(message)
            if case .save = message { throw PairError.connection }
            return result
        })
        await lost.connect()
        lost.edit(work.id) { $0.instructions = "Preserve the empty state." }
        try await settle(lost)
        try require(lost.locked && lost.saving, "lost acknowledgement")
        let resumed = Workspace(file: root.appending(path: "lost.json"), mini: call)
        await resumed.connect()
        try require(resumed.connected && !resumed.saving && resumed.current == lost.current, "acknowledgement recovery")
        let offline = Workspace(file: root.appending(path: "offline.json"), mini: { message in
            if case .save = message { throw PairError.connection }
            return try await call(message)
        })
        await offline.connect()
        offline.edit(work.id) { $0.request = "Recover my offline edit." }
        try await settle(offline)
        try require(offline.locked && offline.saving, "dropped save")
        let recovered = Workspace(file: root.appending(path: "offline.json"), mini: call)
        await recovered.connect()
        try await settle(recovered)
        try require(recovered.connected && !recovered.saving && recovered.current == offline.current, "relaunch after disconnect")
        recovered.removeCurrent()
        try await settle(recovered)
        guard case .library(let final) = try await call(.read) else { throw TestError.failed("final read") }
        try require(final.workflows.isEmpty && final.selected == nil, "removal persisted")
        #if !PAIRED_PROBE
        try await handoff(root, call)
        #endif
        print("Paired save, draft, restore, stale write, disconnect, lost reply and removal passed.")
    }
}

extension PairedChecks {
    static func handoff(_ root: URL, _ call: @escaping MiniCall) async throws {
        let fm = FileManager.default
        let bin = root.appending(path: "TestBin")
        try fm.createDirectory(at: bin, withIntermediateDirectories: true)
        let script = "#!/bin/sh\ntest \"$#\" -eq 1 && printf '%s' \"$1\" > paired-receipt"
        try require(fm.createFile(atPath: bin.appending(path: "codex").path, contents: Data(script.utf8),
                                  attributes: [.posixPermissions: 0o700]), "recipient")
        let helper = URL(fileURLWithPath: "build/test-review")
        let a = Workspace(file: root.appending(path: "first-review.json"), mini: call)
        await a.connect()
        let work = Workflow(project: try Project(root), request: "Restore my filter", destination: .codex)
        a.add(work)
        try await settle(a)
        let b = Workspace(file: root.appending(path: "second-review.json"), mini: call)
        await b.connect()
        a.beginReview()
        guard let stale = a.review else { throw TestError.failed("review") }
        b.edit(work.id) { $0.request = "Restore only the saved filter" }
        try await settle(b)
        var opened = false
        await a.openReview(stale, helper: helper) { _ in opened = true }
        try require(a.conflict && !opened, "a conflicting review must not open Terminal")
        a.keepCopyAndReload()
        for _ in 0..<100 where !a.connected { try await Task.sleep(for: .milliseconds(25)) }
        let files = try fm.contentsOfDirectory(atPath: root.path)
        try require(a.connected && a.current == b.current && files.contains { $0.hasPrefix("Recovery-") }, "copy and reload")
        let question = "What leaves this Mac?"
        a.questions[work.id] = question
        try require(a.answer(question, about: a.current!).contains("over SSH") && !a.saving, "private lookup")
        a.beginReview()
        guard let ticket = a.review else { throw TestError.failed("new review") }
        await a.openReview(ticket, helper: helper) { url in
            guard case .library(let saved) = try await call(.read), saved.workflows.first?.terminalReview != nil else {
                throw TestError.failed("unconfirmed save")
            }
            let process = Process()
            process.executableURL = url
            let pipe = Pipe()
            process.standardInput = pipe
            try process.run()
            try pipe.fileHandleForWriting.write(contentsOf: Data("send\n".utf8))
            try pipe.fileHandleForWriting.close()
            process.waitUntilExit()
            opened = process.terminationStatus == 0
        }
        let text = try String(contentsOf: root.appending(path: "paired-receipt"), encoding: .utf8)
        try require(opened && text == ticket.workflow.brief && !text.contains(question), "paired brief")
        let restored = Workspace(file: root.appending(path: "third-review.json"), mini: call)
        await restored.connect()
        try require(restored.current == a.current && restored.review == nil && restored.questions.isEmpty, "no replay or question sync")
        print("Paired handoff, stale review refusal, recovery copy and private question passed.")
    }
}
