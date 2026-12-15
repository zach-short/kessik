import Foundation

/// One interactive SSH process per operation. Only JSON travels on stdin.
/// A fixed command on the paired mini is the only destination.
final class MiniLink: @unchecked Sendable {
    struct Reply: Decodable { let index: Int; let requests: Int }
    enum Failure: Error { case unavailable }
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let queue = DispatchQueue(label: "Kessik.Mini")
    private let lock = NSLock()
    private var stopped = false

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        stopped = true
        if process.isRunning { process.terminate() }
    }

    deinit { stop() }

    func ask(_ data: Data) async throws -> Reply {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do { continuation.resume(returning: try self.exchange(data)) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }

    private func start() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped else { throw CancellationError() }
        if process.isRunning { return }
        guard process.processIdentifier == 0 else { throw Failure.unavailable }
        let agent = "Services/kessik-local/agent-v1.py"
        if ProcessInfo.processInfo.hostName.split(separator: ".").first == "zach-mac-mini" {
            process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            process.arguments = ["-Iu", FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(agent).path]
        } else {
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
            process.arguments = ["-T", "-o", "ClearAllForwardings=yes", "-o", "BatchMode=yes",
                "-o", "StrictHostKeyChecking=yes", "-o", "ForwardAgent=no", "-o", "ConnectTimeout=5",
                "-o", "ServerAliveInterval=4", "-o", "ServerAliveCountMax=2",
                "mini", "/usr/bin/python3 -Iu ~/" + agent]
        }
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private func exchange(_ data: Data) throws -> Reply {
        try start()
        try input.fileHandleForWriting.write(contentsOf: data + Data([10]))
        var line = Data()
        while line.count < 1024 {
            let chunk = output.fileHandleForReading.availableData
            guard !chunk.isEmpty, line.count + chunk.count <= 1024 else {
                throw Failure.unavailable
            }
            line.append(chunk)
            if line.last == 10 { return try JSONDecoder().decode(Reply.self, from: line) }
        }
        throw Failure.unavailable
    }
}
