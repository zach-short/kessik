import SwiftUI
import AppKit

@MainActor
final class Workspace: ObservableObject {
    private struct Library: Codable {
        var workflows: [Workflow] = []
        var selected: UUID?
    }

    @Published private var library = Library()
    @Published private(set) var busy = false
    @Published private(set) var storageError: String?
    @Published var notice: String?
    @Published var review: Handoff?
    private let file: URL
    private var pending: Task<Void, Never>?
    private var generation = UUID()
    private var unreadable = false

    var workflows: [Workflow] { library.workflows }
    var current: Workflow? { workflows.first { $0.id == library.selected } }
    var locked: Bool { unreadable || storageError != nil }

    init(file: URL = URL.applicationSupportDirectory.appending(path: "Kessik Mac/workflows.json")) {
        self.file = file
        load()
    }

    private func load() {
        do {
            library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: file))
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
        if unreadable { load() } else { save() }
    }

    private func save() {
        guard !unreadable else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(library).write(to: file, options: .atomic)
            storageError = nil
        } catch {
            storageError = "Changes are in memory only. Check \(file.path) before closing Kessik."
        }
    }

    func select(_ id: UUID) {
        guard library.selected != id, !locked, review == nil, workflows.contains(where: { $0.id == id }) else { return }
        cancel()
        notice = nil
        library.selected = id
        save()
    }

    func add(_ work: Workflow) {
        guard !locked, review == nil else { return }
        library.workflows.insert(work, at: 0)
        select(work.id)
    }

    func removeCurrent() {
        guard !locked, review == nil, let id = current?.id else { return }
        cancel()
        notice = nil
        library.workflows.removeAll { $0.id == id }
        library.selected = workflows.first?.id
        save()
    }

    func edit(_ id: UUID, _ change: (inout Workflow) -> Void) {
        guard !locked, review == nil, var work = current, work.id == id, work.terminalReview == nil,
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
        if work.suggestion.isEmpty || before.destination != work.destination {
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

    func draft(using ask: @escaping @Sendable (String) async throws -> String = { try await WorkflowLocal.ask($0) }) {
        guard !locked, !busy, review == nil, let work = current, work.terminalReview == nil else { return }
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
                notice = error.localizedDescription
            }
            pending = nil
        }
    }

    func beginReview() {
        guard !locked, !busy, review == nil, let work = current, work.terminalReview == nil else { return }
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
            guard !locked else { try? FileManager.default.removeItem(at: dir); return }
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
