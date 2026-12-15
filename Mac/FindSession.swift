import AppKit
import ScreenCaptureKit

/// Keep the active image and its recognition together. A late reply must never
/// replace a more recent selection, including after Stop or a window close.
@MainActor
final class FindSession: ObservableObject {
    enum Phase: Equatable {
        case empty, choosing, capturing, reading, ready, failed(String)
    }

    @Published private(set) var phase = Phase.empty
    @Published private(set) var snapshot: WindowSnapshot?
    @Published private(set) var hits: [WindowLine] = []
    @Published private(set) var selection = 0
    @Published private(set) var feedback = ""
    @Published var query = "" {
        didSet { if oldValue != query { search() } }
    }
    @Published private(set) var asking = false
    private var mini: MiniLink?
    private var generation = UUID()
    private var observer: WindowChoice?
    private var work: Task<Void, Never>?
    private var lines: [WindowLine] = []
    private let reader: @Sendable (WindowSnapshot) throws -> [WindowLine]

    init(reader: @escaping @Sendable (WindowSnapshot) throws -> [WindowLine] = { try WindowSearch.read($0) }) {
        self.reader = reader
    }

    var current: WindowLine? { hits.indices.contains(selection) ? hits[selection] : nil }

    func choose() {
        let question = query
        clear()
        query = question
        phase = .choosing
        let id = generation
        let choice = WindowChoice { [weak self] outcome in
            guard let self, self.generation == id, self.phase == .choosing else { return }
            switch outcome {
            case .cancelled: self.clear()
            case .failed:
                self.clear()
                self.phase = .failed("Could not open the window picker. Try again.")
            case .selected(let filter): self.capture(filter)
            }
        }
        observer = choice
        choice.begin()
    }

    func capture(_ filter: SCContentFilter) {
        let id = generation
        phase = .capturing
        let size = filter.contentRect.size
        let dimension = max(size.width, size.height)
        guard dimension > 0, dimension.isFinite else {
            clear()
            phase = .failed("This window has no visible area.")
            return
        }
        let scale = min(CGFloat(filter.pointPixelScale), 4096 / dimension)
        let config = SCStreamConfiguration()
        config.width = max(1, Int(size.width * scale))
        config.height = max(1, Int(size.height * scale))
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        work = Task { [weak self] in
            let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            guard let self, self.generation == id, !Task.isCancelled else { return }
            guard let image else {
                self.clear()
                self.phase = .failed("Could not read that window. Choose another window.")
                return
            }
            self.load(image)
        }
    }

    func load(_ image: CGImage) {
        let question = query
        clear()
        query = question
        let id = generation
        let snapshot = WindowSnapshot(image)
        self.snapshot = snapshot
        phase = .reading
        let reader = reader
        work = Task.detached(priority: .userInitiated) { [weak self] in
            guard !Task.isCancelled else { return }
            let result = try? reader(snapshot)
            guard !Task.isCancelled else { return }
            await self?.accept(result, id: id)
        }
    }

    func sampleFailed() {
        clear()
        phase = .failed("Could not draw the sample. Choose a window instead.")
    }

    private func accept(_ result: [WindowLine]?, id: UUID) {
        guard id == generation else { return }
        work = nil
        guard let result else {
            snapshot = nil
            phase = .failed("Could not read this image. Try another window.")
            return
        }
        lines = result
        phase = result.isEmpty ? .failed("No readable text in this image.") : .ready
        search()
    }

    var miniLines: [WindowLine] {
        var length = 0
        return lines.filter { line in
            guard line.text.unicodeScalars.count <= 160,
                  length + line.text.unicodeScalars.count <= 4800 else { return false }
            length += line.text.unicodeScalars.count
            return true
        }.prefix(80).map { $0 }
    }

    var canAsk: Bool {
        phase == .ready && !asking && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && query.unicodeScalars.count <= 400 && !miniLines.isEmpty
    }

    func askMini() {
        guard canAsk else { return }
        let labels = miniLines
        let payload: [String: Any] = ["kind": "point", "question": query, "lines": labels.map(\.text)]
        guard let data = try? JSONSerialization.data(withJSONObject: payload), data.count <= 64000 else {
            feedback = "Too much text for the mini."
            return
        }
        let client = MiniLink()
        mini = client
        asking = true
        feedback = ""
        Task { [weak self] in
            let result = try? await client.ask(data)
            client.stop()
            guard let self, self.mini === client else { return }
            self.mini = nil
            self.asking = false
            guard let result else {
                self.feedback = "Mini unavailable. Local search still works."
                return
            }
            guard labels.indices.contains(result.index) else {
                self.feedback = "The mini found no clear match."
                return
            }
            self.hits = [labels[result.index]]
            self.selection = 0
            self.feedback = "Mini suggestion"
        }
    }

    func stopMini() {
        mini?.stop()
        mini = nil
        asking = false
    }

    private func search() {
        stopMini()
        hits = WindowSearch.matches(query, in: lines)
        selection = 0
        feedback = ""
    }

    func move(_ step: Int) {
        guard !hits.isEmpty else { return }
        selection = (selection + step + hits.count) % hits.count
        feedback = ""
    }

    func copyLine(to board: NSPasteboard = .general) {
        guard phase == .ready, let line = current else { return }
        board.prepareForNewContents(with: .currentHostOnly)
        feedback = board.setString(line.text, forType: .string) ? "Copied" : "Could not copy"
    }

    func clear() {
        generation = UUID()
        observer?.end()
        observer = nil
        work?.cancel()
        work = nil
        snapshot = nil
        lines = []
        query = ""
        search()
        phase = .empty
    }
}

private final class WindowChoice: NSObject, SCContentSharingPickerObserver {
    enum Outcome { case cancelled, failed, selected(SCContentFilter) }
    private let reply: @MainActor (Outcome) -> Void

    init(reply: @escaping @MainActor (Outcome) -> Void) { self.reply = reply }

    @MainActor func begin() {
        let picker = SCContentSharingPicker.shared
        var config = SCContentSharingPickerConfiguration()
        config.allowedPickerModes = [.singleWindow]
        config.allowsChangingSelectedContent = false
        picker.defaultConfiguration = config
        picker.add(self)
        picker.isActive = true
        picker.present(using: .window)
    }

    @MainActor func end() {
        let picker = SCContentSharingPicker.shared
        picker.remove(self)
        picker.isActive = false
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in reply(.cancelled) }
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                              for stream: SCStream?) {
        Task { @MainActor in reply(.selected(filter)) }
    }

    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in reply(.failed) }
    }
}
