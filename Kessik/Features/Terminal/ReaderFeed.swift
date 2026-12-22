import Citadel
import Foundation
import NIOCore
import Observation

@MainActor
@Observable
final class ReaderFeed {
    enum Phase: Equatable {
        case loading
        case ready
        case notClaude
    }

    private(set) var phase = Phase.loading
    private(set) var blocks: [ReaderBlock] = []
    private(set) var busy = false
    private(set) var stale = false

    @ObservationIgnored private var transcript = ReaderTranscript()
    @ObservationIgnored private var sessionID: String?
    @ObservationIgnored private var offset = 0

    func run(session name: String, client: @escaping @MainActor () -> SSHClient?,
             outputCount: @escaping @MainActor () -> Int, active: @escaping @MainActor () -> Bool) async {
        var lastCount = -1
        var quiet = 0
        while !Task.isCancelled {
            let count = outputCount()
            let due = phase == .loading || (active() && (count != lastCount || quiet >= 5))
            if due, let client = client() {
                lastCount = count
                quiet = 0
                await read(session: name, client: client)
            } else {
                quiet += 1
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func read(session name: String, client: SSHClient) async {
        let command = ReaderSource.command(session: name, sessionID: sessionID, offset: offset)
        do {
            let output = try await withTimeout(15) {
                try await client.executeCommand(command, maxResponseSize: ReaderSource.maxBytes)
            }
            guard let reply = ReaderSource.parse(String(buffer: output)) else {
                if phase == .loading { phase = .notClaude }
                busy = false
                return
            }
            let start = reply.fresh ? ReaderTranscript() : transcript
            let next = await Task.detached { () -> ReaderTranscript in
                var transcript = start
                transcript.append(lines: reply.lines)
                return transcript
            }.value
            transcript = next
            sessionID = reply.sessionID
            offset = reply.size
            if blocks != next.blocks { blocks = next.blocks }
            busy = reply.status == "busy"
            stale = false
            phase = .ready
        } catch {
            if phase == .ready { stale = true }
        }
    }
}
