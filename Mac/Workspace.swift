import SwiftUI
import AppKit

@MainActor
final class Workspace: ObservableObject {
    private struct Recovery: Codable {
        let library: WorkflowLibrary
        let base: UUID?
        let inFlight: UUID?
    }

    private let mini: MiniCall?
    private var base: UUID?
    private var inFlight: UUID?
    private var writer: Task<Void, Never>?
    @Published private(set) var connected = false
    @Published private(set) var connecting = false
    @Published private(set) var saving = false
    @Published private(set) var conflict = false
    @Published private(set) var tooLarge = false
    @Published private(set) var openingTerminal = false
    @Published private var library = WorkflowLibrary()
    @Published private(set) var busy = false
    @Published private(set) var storageError: String?
    @Published var notice: String?
    @Published var review: Handoff?
    private let file: URL
    @Published var questions: [UUID: String] = [:]
    @Published private(set) var checks: [UUID: CheckNote] = [:]
    @Published private(set) var checkError: String?
    private var notesURL: URL { file.appendingPathExtension("checks") }
    private var pending: Task<Void, Never>?
    private var generation = UUID()
    private var unreadable = false

    var workflows: [Workflow] { library.workflows }
    var current: Workflow? { workflows.first { $0.id == library.selected } }
    var paired: Bool { mini != nil }
    var locked: Bool { unreadable || storageError != nil || (paired && !connected) }

    static func configured() -> Workspace {
        if Bundle.main.object(forInfoDictionaryKey: "KessikPaired") as? Bool == true {
            return Workspace(file: URL.applicationSupportDirectory.appending(path: "Kessik Mac/pending.json"),
                             mini: { try await PairedLink.call($0) })
        }
        return Workspace()
    }

    init(file: URL = URL.applicationSupportDirectory.appending(path: "Kessik Mac/workflows.json"), mini: MiniCall? = nil) {
        self.file = file
        self.mini = mini
        if mini == nil { load() }
        do {
            checks = try JSONDecoder().decode([UUID: CheckNote].self, from: Data(contentsOf: notesURL))
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            checkError = "Cannot read local checks. Restore " + notesURL.path
        }
    }

    // Local observations never enter a model prompt, the paired library or a review ticket.
    func record(_ note: CheckNote?, for work: Workflow) {
        guard !locked, current == work, checkError == nil,
              note == nil || (work.terminalReview != nil && note?.review == work.terminalReview) else { return }
        var next = checks
        next[work.id] = note
        do {
            try JSONEncoder().encode(next).write(to: notesURL, options: .atomic)
            checks = next
        } catch {
            notice = "Could not save the check on this Mac. Check disk space."
        }
    }

    private func load() {
        do {
            library = try JSONDecoder().decode(WorkflowLibrary.self, from: Data(contentsOf: file))
            storageError = nil
            unreadable = false
        } catch CocoaError.fileReadNoSuchFile {
            if unreadable { storageError = "Restore workflows.json before trying again." }
        } catch {
            unreadable = true
            storageError = "Cannot read \(file.path). Kessik kept the original file."
        }
    }

    func retryStorage() {
        if paired {
            Task { await connect() }
        } else if unreadable { load() } else { save() }
    }

    private func save() {
        guard !unreadable else { return }
        if paired {
            library.revision = UUID()
            queueSave()
            return
        }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(library).write(to: file, options: .atomic)
            storageError = nil
        } catch {
            storageError = "Changes are in memory only. Check \(file.path) before closing Kessik."
        }
    }

    // A durable outbox covers quitting mid-save, including a lost acknowledgement.
    // Never retry model requests or launches when reconnecting.
    func connect() async {
        guard let mini, !connecting, writer == nil, !busy, !openingTerminal, review == nil else { return }
        connecting = true
        connected = false
        storageError = nil
        defer { connecting = false }
        do {
            let recovery: Recovery?
            if saving {
                recovery = Recovery(library: library, base: base, inFlight: inFlight)
            } else {
                do { recovery = try JSONDecoder().decode(Recovery.self, from: Data(contentsOf: file)) }
                catch CocoaError.fileReadNoSuchFile { recovery = nil }
            }
            guard case .library(let remote) = try await mini(.read) else { throw PairError.connection }
            if let recovery, recovery.library.revision != remote.revision {
                library = recovery.library
                base = recovery.base
                inFlight = recovery.inFlight
                saving = true
                guard base == remote.revision || (inFlight != nil && inFlight == remote.revision) else {
                    throw PairError.stale
                }
                base = remote.revision
                inFlight = nil
                connected = true
                queueSave()
            } else {
                if recovery != nil { try FileManager.default.removeItem(at: file) }
                library = remote
                base = remote.revision
                inFlight = nil
                saving = false
                connected = true
            }
            conflict = false
        } catch { failSync(error) }
    }

    func keepCopyAndReload() {
        guard conflict, !connecting else { return }
        do {
            let copy = file.deletingLastPathComponent().appending(path: "Recovery-\(UUID().uuidString).json")
            try FileManager.default.moveItem(at: file, to: copy)
            notice = "Your unsent copy is at \(copy.path)."
            saving = false
            conflict = false
            Task { await connect() }
        } catch { storageError = "Cannot preserve the local copy. Check disk space." }
    }

    private func failSync(_ error: Error) {
        if busy { cancel() }
        connected = false
        conflict = (error as? PairError) == .stale
        storageError = error.localizedDescription
    }

    private func checkpoint() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let pending = Recovery(library: library, base: base, inFlight: inFlight)
        try JSONEncoder().encode(pending).write(to: file, options: .atomic)
    }

    private func queueSave() {
        guard let mini else { return }
        saving = true
        tooLarge = false
        do { try checkpoint() } catch { failSync(error); return }
        guard writer == nil else { return }
        writer = Task {
            defer { writer = nil }
            do {
                while connected, library.revision != base {
                    try await Task.sleep(for: .milliseconds(350))
                    guard connected else { return }
                    let snapshot = library
                    inFlight = snapshot.revision
                    try checkpoint()
                    switch try await mini(.save(snapshot, previous: base)) {
                    case .saved(let version) where version == snapshot.revision: base = version
                    case .conflict: throw PairError.stale
                    default: throw PairError.connection
                    }
                    inFlight = nil
                    if snapshot.revision != library.revision { try checkpoint() }
                }
                guard connected else { return }
                try FileManager.default.removeItem(at: file)
                saving = false
            } catch PairError.tooLarge {
                tooLarge = true
                inFlight = nil
            } catch { failSync(error) }
        }
    }

    func events() async throws -> [MiniEvent] {
        guard let mini, case .events(let events) = try await mini(.events) else { throw PairError.connection }
        return events
    }

    func select(_ id: UUID) {
        guard library.selected != id, !openingTerminal, !locked, review == nil, workflows.contains(where: { $0.id == id }) else { return }
        cancel()
        notice = nil
        library.selected = id
        save()
    }

    func add(_ work: Workflow) {
        guard !openingTerminal, !locked, review == nil else { return }
        library.workflows.insert(work, at: 0)
        select(work.id)
    }

    func removeCurrent() {
        guard !openingTerminal, !locked, review == nil, let id = current?.id else { return }
        cancel()
        notice = nil
        if checks[id] != nil, let work = current {
            record(nil, for: work)
            guard checks[id] == nil else { return }
        }
        questions[id] = nil
        library.workflows.removeAll { $0.id == id }
        library.selected = workflows.first?.id
        save()
    }

    func edit(_ id: UUID, _ change: (inout Workflow) -> Void) {
        guard !openingTerminal, !locked, review == nil, var work = current, work.id == id, work.terminalReview == nil,
              let index = workflows.firstIndex(where: { $0.id == id }) else { return }
        let before = work
        change(&work)
        if work.localOverride { work.destination = .local }
        guard before != work else { return }
        cancel()
        notice = nil
        if before.request != work.request || before.excerpt != work.excerpt || before.instructions != work.instructions {
            work.suggestion = ""
            work.includeSuggestion = false
        }
        if work.suggestion.isEmpty || before.destination != work.destination || (before.includeSuggestion && before.suggestion != work.suggestion) {
            work.includeSuggestion = false
        }
        library.workflows[index] = work
        save()
    }

    func cancel() {
        generation = UUID()
        pending?.cancel()
        pending = nil
        if busy { notice = "Stopped. Kessik will ignore any late reply." }
        busy = false
    }

    func draft() {
        guard let mini else { draft { try await WorkflowLocal.ask($0) }; return }
        draft { prompt in
            switch try await mini(.draft(prompt)) {
            case .answer(let text): return text
            case .modelUnavailable: throw PairError.model
            default: throw PairError.connection
            }
        }
    }

    func draft(using ask: @escaping @Sendable (String) async throws -> String) {
        guard !locked, !busy, !tooLarge, !openingTerminal, review == nil, let work = current, work.terminalReview == nil else { return }
        do { try work.validate(work.prompt) } catch { notice = error.localizedDescription; return }
        notice = nil
        busy = true
        let run = UUID()
        generation = run
        pending = Task {
            do {
                try Task.checkCancellation()
                let answer = try await ask(work.prompt)
                guard generation == run, current == work else { return }
                try work.validate(work.prompt)
                busy = false
                edit(work.id) { $0.suggestion = answer; $0.includeSuggestion = false }
            } catch {
                guard generation == run else { return }
                busy = false
                if paired && (error as? PairError) == .connection { failSync(error) }
                else { notice = error.localizedDescription }
            }
            pending = nil
        }
    }

    func beginReview() {
        guard !locked, !busy, !tooLarge, !openingTerminal, review == nil, let work = current, work.terminalReview == nil else { return }
        do {
            review = try Handoff(work)
            notice = nil
        } catch { notice = error.localizedDescription }
    }

    /// Commit the attempt before crossing the process boundary. Never replay it on launch.
    func openReview(_ ticket: Handoff, helper: URL, open: (URL) async throws -> Void) async {
        guard !locked, review == ticket, current == ticket.workflow else { return }
        review = nil
        do {
            let executable = try ticket.prepare(helper: helper)
            let dir = executable.deletingLastPathComponent()
            defer {
                Task {
                    try? await Task.sleep(for: .seconds(300))
                    try? FileManager.default.removeItem(at: dir)
                }
            }
            edit(ticket.workflow.id) { $0.terminalReview = Date() }
            openingTerminal = true
            defer { openingTerminal = false }
            // A stale paired draft cannot open a Terminal review. Wait for the
            // conditional save of this exact attempt before crossing the boundary.
            if paired { await writer?.value }
            guard !locked, !saving, !tooLarge else {
                try? FileManager.default.removeItem(at: dir)
                notice = "Terminal did not open. Check the saved version before making another review."
                return
            }
            do { try await open(executable) } catch {
                try? FileManager.default.removeItem(at: dir)
                if let i = workflows.firstIndex(where: { $0.id == ticket.workflow.id }) {
                    library.workflows[i].terminalReview = nil
                    save()
                }
                throw error
            }
        } catch { notice = error.localizedDescription }
    }

    func showTerminal(_ ticket: Handoff) async {
        guard let helper = Bundle.main.url(forAuxiliaryExecutable: "KessikReview") else {
            review = nil
            notice = "Cannot find the review tool. Rebuild Kessik Mac."
            return
        }
        await openReview(ticket, helper: helper) { url in
            let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: terminal,
                                                    configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
