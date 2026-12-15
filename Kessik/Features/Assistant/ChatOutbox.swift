import Foundation
import Observation

/// One chat screen on the Assistant page's navigation path. `instance` is new for every push, so
/// a message can be aimed at one screen, never at an old chat of the same conversation.
struct ChatTarget: Hashable {
    var convID: Int?
    /// The Mac that was active when the screen opened.
    var mac: UUID?
    var instance = UUID()
}

/// A message from the shell's chat box on its way to a chat.
struct PendingSend: Equatable {
    var id = UUID()
    var text: String
    /// The chat screen that may take it. Nil until the Assistant page has chosen one.
    var target: UUID?
    var fromComposer = false
}

/// The hand-off between the shell's chat box and a chat (Kessik Home). The shell owns the box and
/// its draft. A send becomes a `PendingSend`. The Assistant page aims it at the chat on top of its
/// own path, or at a new chat it pushes. Only that screen takes it, and it never outlives one
/// hand-off: whatever is not taken goes back into the box.
@MainActor
@Observable
final class ChatOutbox {
    var focused = false
    var showsJump = false
    var jumpRevision = 0
    nonisolated static let waitNotice = "Wait for the reply to finish."

    static let deletingNotice = "This chat is being deleted."
    static let noMacNotice = "Choose a Mac first."
    static let lostNotice = "The message did not reach a chat. It is back in the box."
    /// The fixed refusals of the mini (home-server item 218), word for word: a send to an earlier
    /// chat, and a send to a project or manual channel.
    nonisolated static let earlierReadOnly = "This is an earlier chat and it is read only. Send your message in Everything, your one chat."
    nonisolated static let channelReadOnly = "Channels are groups in Tasks now. Send your message in Everything, your one chat."
    /// The line an earlier chat shows in place of the chat box (item 127).
    static let earlierLine = "This is an earlier chat. Send your message in Everything."

    /// What is typed in the chat box. It lives here, so a tab change does not lose it.
    private(set) var draftProject: String?
    var draft = "" {
        didSet {
            if let draftProject, !draft.contains(draftProject) { self.draftProject = nil }
        }
    }
    /// Set when a tap puts text in the box, so the shell can focus the box (items 82 and 83).
    var wantsFocus = false
    var pending: PendingSend?
    /// A short line shown above the box.
    var notice: String?
    /// New for every notice, so a repeated line restarts its timer.
    var noticeID = UUID()
    /// True while a page pushed from Chat has its own text field, so the box steps aside.
    var boxHidden = false

    /// The project is visible in the question. Opening the drawer never sends a
    /// message or silently adds a different project to an unfinished request.
    func prepareProjectQuestion(_ repo: String, topic: String? = nil) {
        guard pending == nil, draft.isEmpty else {
            notice = pending == nil ? "Finish your draft before asking about \(repo)." : Self.waitNotice
            noticeID = UUID()
            return
        }
        notice = nil
        draftProject = repo
        if let topic {
            let title = String(reflecting: topic)
            draft = "In \(repo), is the board item titled \(title) still relevant? Explain only. Do not run the task."
        } else {
            draft = "What should we work on next in \(repo)?"
        }
    }

    func prepareProjectDraft(_ text: String, project: String) {
        guard pending == nil, draft.isEmpty else {
            notice = pending == nil ? "Finish your draft first." : Self.waitNotice
            noticeID = UUID()
            return
        }
        notice = nil
        draft = text
        draftProject = project
        wantsFocus = true
    }

    /// The box sends a message.
    /// It never replaces a send that waits: the new text goes back into the box.
    func submit(_ text: String, fromComposer: Bool = false) {
        if pending != nil {
            restore(text, notice: Self.waitNotice)
            return
        }
        notice = nil
        pending = PendingSend(text: text, fromComposer: fromComposer)
    }

    enum Decision: Equatable {
        case deliver(UUID)
        case startNew
    }

    /// Where a send goes: the chat on top of the path while it is on the active Mac, else a new chat.
    nonisolated static func decide(top: ChatTarget?, activeMac: UUID?) -> Decision {
        if let top, top.mac == activeMac { return .deliver(top.instance) }
        return .startNew
    }

    /// Aims the pending message at a screen.
    func route(to instance: UUID) {
        pending?.target = instance
    }

    /// The screen `instance` takes its message. Any other screen gets nothing.
    func take(for instance: UUID) -> String? {
        guard let pending, pending.target == instance else { return nil }
        self.pending = nil
        return pending.text
    }

    /// Puts text back in the box above what is typed there now, so neither is lost.
    func restore(_ text: String, notice: String? = nil) {
        draft = draft.isEmpty ? text : text + "\n" + draft
        self.notice = notice
        noticeID = UUID()
    }

    /// A chat that cannot send now (a reply is running) gives the text back with a short line.
    func bounce(_ text: String, notice: String = ChatOutbox.waitNotice) {
        restore(text, notice: notice)
    }

    /// The chat a send from the Chat tab names (item 127): Everything when the mini named it, so a
    /// send never goes to an earlier chat. A mini older than item 218 names none; the chat on screen
    /// (the stand-in of item 130, or nil for a new chat) is used then.
    nonisolated static func sendConv(shown: Int?, primary: Int?) -> Int? {
        primary ?? shown
    }

    /// The payload of `send`: `{"conv": null, "text"}` or `{"conv": <id>, "text"}`.
    nonisolated static func sendPayload(_ text: String, shown: Int?, primary: Int?) -> [String: Any] {
        let conv: Any = sendConv(shown: shown, primary: primary) ?? NSNull()
        return ["text": text, "conv": conv]
    }

    private struct Unconfirmed {
        let id: String
        let account: String
        let conv: Int?
        let text: String
    }
    @ObservationIgnored private var unconfirmed: Unconfirmed?
    static let uncertainNotice = "Delivery is uncertain. Check Chat before sending again."

    /// On a lost acknowledgement, ask for the receipt once. Never repeat the send automatically.
    /// A manual retry of the same text on this account keeps its ID until the mini answers.
    func deliver(_ payload: [String: Any], id: UUID, account: String, current: () -> Bool,
                 call: (String, [String: Any]) async throws -> AssistantReply.SentSurface) async throws -> AssistantReply.SentSurface {
        guard let text = payload["text"] as? String, let target = payload["conv"] else {
            throw AssistantRequest.BadArgument()
        }
        guard current() else { throw CancellationError() }
        let conv = target as? Int
        let retry = unconfirmed.flatMap { prior in
            // An unnamed primary chat can acquire its ID on reconnect. The mini verifies the target again.
            prior.account == account && (prior.conv == conv || prior.conv == nil) && prior.text == text ? prior.id : nil
        }
        let key = retry ?? id.uuidString.lowercased()
        var request = payload
        request["request_id"] = key
        var sent: AssistantReply.SentSurface
        do {
            sent = try await call("send", request)
        } catch {
            if let refusal = error as? AssistantLink.Refused, Self.refusal(refusal.message) != nil { throw error }
            unconfirmed = Unconfirmed(id: key, account: account, conv: conv, text: text)
            guard current(), !Task.isCancelled,
                  let receipt = try? await call("send-receipt", ["request_id": key, "conv": target]),
                  receipt.requestId == key, receipt.recovered == true else { throw error }
            sent = receipt
        }
        guard sent.conv > 0, sent.turn > 0, sent.message > 0, conv == nil || sent.conv == conv,
              (sent.requestId == key && sent.recovered != nil) || (sent.requestId == nil && sent.recovered == nil) else {
            unconfirmed = Unconfirmed(id: key, account: account, conv: conv, text: text)
            throw AssistantLink.Refused(message: Self.uncertainNotice)
        }
        if retry != nil { sent.recovered = true }
        if unconfirmed?.id == key { unconfirmed = nil }
        return sent
    }

    /// The fixed refusal a failed send carries, if it is one. The mini adds the error kind first
    /// ("ValueError: "), so the text is found inside the message.
    nonisolated static func refusal(_ message: String) -> String? {
        [earlierReadOnly, channelReadOnly].first { message.contains($0) }
    }

    /// A send the mini refused with a fixed text: the text goes back into the box and the line
    /// says why. False for any other failure, which the chat handles as before.
    @discardableResult
    func refused(_ text: String, message: String) -> Bool {
        guard let fixed = Self.refusal(message) else { return false }
        restore(text, notice: fixed)
        return true
    }

    /// Ends a hand-off that nothing took: the text goes back into the box.
    func expire(_ id: UUID) {
        guard let pending, pending.id == id else { return }
        self.pending = nil
        restore(pending.text, notice: Self.lostNotice)
    }
}
