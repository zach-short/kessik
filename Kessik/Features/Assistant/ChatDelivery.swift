import SwiftUI

extension EnvironmentValues {
    // Older tab shells keep hidden pages mounted.
    @Entry var chatVisible = true
}

/// One owner of transcript reads. The send and its receipt live outside the
/// reader, so a new foreground session can only resume reads.
@MainActor @Observable
final class ChatDelivery {
    struct Receipt {
        let message: Int
        let turn: Int
        let text: String
    }

    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private(set) var generation = UUID()
    @ObservationIgnored private(set) var visible = false
    private(set) var sending = false
    private(set) var receipt: Receipt?
    private(set) var status = "Thinking"
    private(set) var interrupted = false

    func setVisible(_ value: Bool) {
        visible = value
        if !value { stop() }
    }

    func stop() {
        generation = UUID()
        reader?.cancel()
        reader = nil
    }

    func offline() {
        guard !sending else { return }
        stop()
        interrupted = true
        status = "Waiting for a connection"
    }

    func beginSend() {
        stop()
        sending = true
        interrupted = false
        status = "Sending"
    }

    func endSend(_ receipt: Receipt? = nil) {
        sending = false
        self.receipt = receipt
        status = receipt == nil ? "Thinking" : "Received by the Mac"
    }

    /// Space the first few snapshots across the start of the turn. The
    /// confirmed owner bubble needs no round trip. Keep the old steady rate.
    static func delay(step: Int, failures: Int) -> Duration {
        if failures > 0 { return .seconds(min(30, 1 << min(failures - 1, 5))) }
        return .milliseconds(300 * min(step, 5))
    }

    static func label(_ turn: Assistant.Turn?) -> String {
        guard let turn, turn.isRunning else { return "Waiting for a reply" }
        if turn.status == "queued" { return "Queued on the Mac" }
        // Only fixed server activity codes. Never display a generated status.
        switch turn.activity {
        case "reading": return "Reading"
        case "checking": return "Checking"
        case "searching": return "Searching"
        case "saving": return "Saving"
        case "working": return "Working"
        default: return "Thinking"
        }
    }

    struct InvalidSnapshot: Error {}

    static func validate(_ page: AssistantReply.ConvPage, conv: Int, after: Int?,
                         last: Int, minimumTurn: Int?, receipt: Receipt?) throws {
        if let turn = page.turn, turn.convId != conv || turn.id <= 0 { throw InvalidSnapshot() }
        if let minimumTurn, (page.turn?.id ?? 0) < minimumTurn { throw InvalidSnapshot() }
        var high = after ?? 0
        for row in page.messages {
            guard row.id > high else { throw InvalidSnapshot() }
            high = row.id
        }
        guard high >= last else { throw InvalidSnapshot() }
        if let receipt {
            guard high >= receipt.message, (page.turn?.id ?? 0) >= receipt.turn else { throw InvalidSnapshot() }
            if receipt.message > (after ?? 0), page.older == nil || receipt.message >= (page.messages.first?.id ?? 0) {
                guard page.messages.contains(where: { $0.id == receipt.message && $0.isUser }) else {
                    throw InvalidSnapshot()
                }
            }
        }
    }

    /// A nil cursor asks for the newest page. Later reads use the last stored
    /// message, never a local bubble. A canceled transport can still return.
    func follow(conv: Int, after: Int?, last: Int, current: @escaping () -> Bool,
                read: @escaping (Int?) async throws -> AssistantReply.ConvPage,
                apply: @escaping (AssistantReply.ConvPage, Bool) -> Void,
                failed: @escaping (Error?, Bool) -> Void,
                finished: @escaping (Assistant.Turn?) async -> Void) {
        guard visible, !sending else { return }
        stop()
        let token = generation
        reader = Task {
            defer { if generation == token { reader = nil } }
            @MainActor func valid() -> Bool { !Task.isCancelled && generation == token && visible && current() }
            var cursor = after
            var step = after == nil ? 0 : 1
            var failures = 0
            var continuous = true
            var minimumTurn = receipt?.turn
            let deadline = ContinuousClock.now + .seconds(600)
            while valid(), ContinuousClock.now < deadline {
                let wait = Self.delay(step: step, failures: failures)
                if wait > .zero { try? await Task.sleep(for: wait) }
                guard valid() else { return }
                do {
                    let page = try await read(cursor)
                    guard valid() else { return }
                    try Self.validate(page, conv: conv, after: cursor, last: cursor ?? last,
                                      minimumTurn: minimumTurn, receipt: receipt)
                    interrupted = false
                    failures = 0
                    receipt = nil
                    status = Self.label(page.turn)
                    apply(page, cursor == nil)
                    guard page.turn?.isRunning == true else {
                        status = "Thinking"
                        await finished(continuous ? page.turn : nil)
                        return
                    }
                    minimumTurn = page.turn?.id
                    cursor = page.messages.last?.id ?? cursor ?? 0
                    step += 1
                } catch {
                    guard valid() else { return }
                    continuous = false
                    failures += 1
                    interrupted = true
                    status = "Waiting to reconnect"
                    if error is LoginGate.Failure || error is AssistantLink.Refused || error is DecodingError {
                        status = "Waiting for a connection"
                        failed(error, true)
                        return
                    }
                    if failures == 1 { failed(error, false) }
                }
            }
            if valid() {
                interrupted = true
                failed(nil, true)
            }
        }
    }
}
