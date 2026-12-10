import Observation

/// The hand-off between the shell's chat box and the open chat (Kessik Home). The shell owns the
/// box and its draft. A send puts the text in `pending`; the open chat takes it, or the Assistant
/// page opens a new chat that takes it.
@Observable
final class ChatOutbox {
    /// What is typed in the chat box. It lives here, so a tab change does not lose it.
    var draft = ""
    /// A message sent from the box that no chat has taken yet.
    var pending: String?
    /// How many chat screens are open. The Assistant page opens a chat only when none is.
    var openChats = 0

    /// Takes the pending message, or nil.
    func take() -> String? {
        defer { pending = nil }
        return pending
    }
}
