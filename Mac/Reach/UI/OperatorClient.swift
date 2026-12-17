import Foundation

// The bar's link to the general operator (General/operator_loop.py serve).
// The operator owns observe, plan, act and verify. The bar shows its state and
// target, sends requests, corrections, Stop and approvals, and nothing else.
@MainActor
final class OperatorClient: ObservableObject {
    enum Phase: String { case idle, listening, thinking, acting, waiting, stopped, suspended, done, unavailable }

    @Published var phase: Phase = .idle
    @Published var target = ""
    @Published var say = ""
    @Published var goal = ""
    @Published var partial = ""
    @Published var speculative = false
    @Published var detail = ""
    @Published var answer: String?
    @Published var verified: Bool?
    @Published var needsApproval = false

    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var axBroker: AXBroker?
    let backend: String
    let model: String

    init(backend: String = ProcessInfo.processInfo.environment["REACH_OPERATOR_BACKEND"] ?? "mac",
         model: String = ProcessInfo.processInfo.environment["REACH_OPERATOR_MODEL"] ?? "sonnet") {
        self.backend = backend
        self.model = model
    }

    static var script: URL? {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("General/operator_loop.py")
        if let bundled, FileManager.default.fileExists(atPath: bundled.path) { return bundled }
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../General/operator_loop.py").standardizedFileURL
        return FileManager.default.fileExists(atPath: source.path) ? source : nil
    }

    var busy: Bool { [.thinking, .acting, .waiting].contains(phase) }

    /// Start the service early, so its planner is warm when the person speaks.
    func prepare() {
        guard process == nil else { return }
        guard let script = Self.script else {
            phase = .unavailable
            detail = "The general operator is not bundled with this build."
            return
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["python3", "-B", script.path, "serve", "--backend", backend, "--model", model]
        p.currentDirectoryURL = script.deletingLastPathComponent()
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = (env["PATH"] ?? "") + ":/opt/homebrew/bin:/usr/local/bin:" + NSHomeDirectory() + "/.local/bin"
        if axBroker == nil { axBroker = AXBroker() }
        if let broker = axBroker { env["REACH_AX_SOCKET"] = broker.socketPath }
        p.environment = env
        let toChild = Pipe(), fromChild = Pipe()
        p.standardInput = toChild
        p.standardOutput = fromChild
        p.standardError = FileHandle.nullDevice
        fromChild.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            Task { @MainActor in self?.receive(data) }
        }
        p.terminationHandler = { [weak self] _ in
            Task { @MainActor in
                self?.process = nil
                if self?.busy == true { self?.phase = .stopped; self?.detail = "The operator ended." }
            }
        }
        do {
            try p.run()
            process = p
            input = toChild.fileHandleForWriting
        } catch {
            phase = .unavailable
            detail = "Could not start the operator: python3 was not found."
        }
    }

    func ask(_ text: String) {
        prepare()
        answer = nil
        verified = nil
        needsApproval = false
        speculative = false
        goal = ""
        partial = ""
        send(["type": "request", "text": text])
    }

    func sendPartial(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        prepare()
        partial = clean
        send(["type": "partial", "text": clean])
    }

    func commit(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        prepare()
        answer = nil
        verified = nil
        needsApproval = false
        speculative = false
        partial = ""
        send(["type": "commit", "text": clean])
    }

    func cancelSpeculative() {
        guard speculative || phase == .listening || !goal.isEmpty else { return }
        speculative = false
        goal = ""
        partial = ""
        send(["type": "cancel_speculative"])
    }

    func stop() {
        needsApproval = false
        speculative = false
        goal = ""
        partial = ""
        send(["type": "stop"])
    }

    func approve(_ yes: Bool) {
        needsApproval = false
        send(["type": "approve", "yes": yes])
    }

    func shutdown() {
        stop()
        try? input?.close()
        process?.terminate()
        process = nil
    }

    private func send(_ packet: [String: Any]) {
        guard let input, var data = try? JSONSerialization.data(withJSONObject: packet) else { return }
        data.append(10)
        try? input.write(contentsOf: data)
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 10) {
            let line = buffer[buffer.startIndex..<end]
            buffer.removeSubrange(buffer.startIndex...end)
            if let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { apply(event) }
        }
    }

    func apply(_ event: [String: Any]) {
        switch event["event"] as? String {
        case "state":
            phase = Phase(rawValue: event["state"] as? String ?? "") ?? phase
            if let t = event["target"] as? [String: Any] {
                target = ["computer", "app", "window"].compactMap { t[$0] as? String }.filter { !$0.isEmpty }.joined(separator: " / ")
            }
            if let s = event["say"] as? String { say = s }
            if let sp = event["speculative"] as? Bool {
                speculative = sp
            } else if phase != .listening {
                speculative = false
            }
            if let g = event["goal"] as? String {
                goal = g
            } else if speculative, let s = event["say"] as? String, !s.isEmpty {
                goal = s
            } else if [.idle, .stopped, .done, .suspended].contains(phase) {
                goal = ""
            }
            if let p = event["partial"] as? String {
                partial = p
            } else if [.idle, .stopped, .done, .suspended].contains(phase) {
                partial = ""
            }
            detail = event["detail"] as? String ?? (phase == .thinking ? "" : detail)
            if let v = event["verified"] as? Bool { verified = v }
            needsApproval = phase == .waiting && event["action"] != nil
        case "speculative_discarded":
            goal = ""
            speculative = false
        case "answer":
            answer = event["text"] as? String
        case "refused", "declined":
            detail = event["why"] as? String ?? detail
        default:
            break
        }
    }
}
