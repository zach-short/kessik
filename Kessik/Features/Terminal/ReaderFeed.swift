import Citadel
import Foundation
import NIOCore
import Observation

/// Keeps the reader's conversation in step with the Claude Code session in a tmux pane. It reads
/// the new part of the transcript on its own exec channel, so the shell channel is not touched.
@MainActor
@Observable
final class ReaderFeed {
    enum Phase: Equatable {
        case loading
        case ready
        /// The pane does not run Claude Code, so there is nothing to read. The terminal shows.
        case notClaude
    }

    private(set) var phase = Phase.loading
    private(set) var blocks: [ReaderBlock] = []
    /// Claude Code says it works on a turn.
    private(set) var busy = false
    /// The last read failed. The next one may work, so this is a quiet line, not a card.
    private(set) var stale = false

    @ObservationIgnored private var transcript = ReaderTranscript()
    @ObservationIgnored private var sessionID: String?
    @ObservationIgnored private var offset = 0

    /// Reads once a second while output arrives, and every five seconds when it is quiet, because a
    /// message can land in the file with no change on the screen. `active` is false while the
    /// terminal shows; the first read runs anyway, to learn whether the pane runs Claude Code.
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
                // A session that was Claude Code and now is a shell keeps what it showed.
                if phase == .loading { phase = .notClaude }
                busy = false
                return
            }
            let start = reply.fresh ? ReaderTranscript() : transcript
            // A long first read takes a moment to decode, so it runs off the main thread.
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
