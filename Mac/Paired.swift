import Foundation

struct WorkflowLibrary: Codable, Equatable {
    var workflows: [Workflow] = []
    var selected: UUID?
    var revision: UUID?
}

struct MiniEvent: Codable, Identifiable, Equatable {
    let id: Int
    let date: Date
    let kind: String
    var label: String {
        switch kind {
        case "working": "Request received"
        case "needs": "Asked for input"
        case "stop": "Turn stopped"
        case "end": "Session ended"
        default: "Unknown"
        }
    }
}

enum MiniRequest: Codable {
    case read
    case save(WorkflowLibrary, previous: UUID?)
    case draft(String)
    case events
}

enum MiniResponse: Codable {
    case library(WorkflowLibrary)
    case saved(UUID)
    case conflict
    case answer(String)
    case events([MiniEvent])
    case failed
    case modelUnavailable
}

enum PairError: LocalizedError {
    case connection, stale, model, tooLarge
    var errorDescription: String? {
        switch self {
        case .connection: "Cannot reach the mini. Check the SSH connection and try again."
        case .stale: "The mini has a different version. Kessik kept your edits on this Mac."
        case .model: "The model on the mini could not draft a reply. Check port 8080 on the mini."
        case .tooLarge: "The paired workspace exceeds 8 MB. Remove a workflow or shorten an attachment."
        }
    }
}

typealias MiniCall = @Sendable (MiniRequest) async throws -> MiniResponse

/// One request per SSH process. No remote shell arguments come from a workflow.
final class PairedLink: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var cancelled = false

    static func call(_ message: MiniRequest) async throws -> MiniResponse {
        let request = PairedLink()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result { try request.exchange(message) })
                }
            }
        } onCancel: { request.stop() }
    }

    private func stop() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
        if process.isRunning { process.terminate() }
    }

    private func exchange(_ message: MiniRequest) throws -> MiniResponse {
        let data = try JSONEncoder().encode(message)
        guard data.count <= 8 * 1024 * 1024 else { throw PairError.tooLarge }
        let input = Pipe(), output = Pipe()
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        #if PAIRED_PROBE
        let tool = "exec ~/Services/kessik-local/workflows-probe"
        #else
        let tool = "exec ~/Services/kessik-local/workflows-v1"
        #endif
        process.arguments = ["-T", "-o", "ClearAllForwardings=yes", "-o", "BatchMode=yes",
            "-o", "StrictHostKeyChecking=yes", "-o", "ForwardAgent=no", "-o", "ConnectTimeout=6",
            "-o", "ServerAliveInterval=5", "-o", "ServerAliveCountMax=2", "mini", tool]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        lock.lock()
        guard !cancelled else { lock.unlock(); throw CancellationError() }
        do { try process.run() } catch { lock.unlock(); throw PairError.connection }
        lock.unlock()
        let timeout: Double
        if case .draft = message { timeout = 135 } else { timeout = 25 }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in self?.stop() }
        defer { stop() }
        do {
            try input.fileHandleForWriting.write(contentsOf: data)
            try input.fileHandleForWriting.close()
            var reply = Data()
            while let part = try output.fileHandleForReading.read(upToCount: 65536), !part.isEmpty {
                guard reply.count + part.count <= 9 * 1024 * 1024 else { throw PairError.connection }
                reply.append(part)
            }
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw PairError.connection }
            return try JSONDecoder().decode(MiniResponse.self, from: reply)
        } catch { throw PairError.connection }
    }
}
