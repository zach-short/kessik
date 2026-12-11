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
}

/// The hand-off between the shell's chat box and a chat (Kessik Home). The shell owns the box and
/// its draft. A send becomes a `PendingSend`. The Assistant page aims it at the chat on top of its
/// own path, or at a new chat it pushes. Only that screen takes it, and it never outlives one
/// hand-off: whatever is not taken goes back into the box.
@MainActor
@Observable
final class ChatOutbox {
    static let waitNotice = "Wait for the reply to finish."

    /// A task typed in the shell's box on the Tasks tab. The Tasks page takes it and adds it.
    var taskDraft: String?
    static let deletingNotice = "This chat is being deleted."
    static let noMacNotice = "Choose a Mac first."
    static let lostNotice = "The message did not reach a chat. It is back in the box."
    /// The fixed refusals of the mini (home-server item 218), word for word: a send to an earlier
    /// chat, and a send to a project or manual channel.
    static let earlierReadOnly = "This is an earlier chat and it is read only. Send your message in Everything, your one chat."
    static let channelReadOnly = "Channels are groups in Tasks now. Send your message in Everything, your one chat."
    /// The line an earlier chat shows in place of the chat box (item 127).
    static let earlierLine = "This is an earlier chat. Send your message in Everything."

    /// What is typed in the chat box. It lives here, so a tab change does not lose it.
    var draft = ""
    /// Set when a tap puts text in the box, so the shell can focus the box (items 82 and 83).
    var wantsFocus = false
    var pending: PendingSend?
    /// A short line shown above the box.
    var notice: String?
    /// New for every notice, so a repeated line restarts its timer.
    var noticeID = UUID()
    /// True while a page pushed from Chat has its own text field, so the box steps aside.
    var boxHidden = false

    /// The box sends a message.
    /// It never replaces a send that waits: the new text goes back into the box.
    func submit(_ text: String) {
        if pending != nil {
            restore(text, notice: Self.waitNotice)
            return
        }
        notice = nil
        pending = PendingSend(text: text)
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
