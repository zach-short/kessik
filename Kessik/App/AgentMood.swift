import Foundation

/// The one state an agent mark shows (polish audit 7.1 and 7.2). Every mark draws every state.
/// A state changes the color, the posture and the tempo of a mark at once, so color is never the
/// only cue. Voice has two states, listening and speaking, that share one row of the audit table.
enum AgentMood: String, CaseIterable, Equatable {
    case idle
    case warmingUp
    case connecting
    case working
    case waiting
    case notConnected
    case error
    case listening
    case speaking

    /// The VoiceOver label. `activity` is the short text of what the agent does now; only the
    /// working state reads it.
    func label(activity: String? = nil) -> String {
        switch self {
        case .idle: return "Connected"
        case .warmingUp: return "Connected. The model is loading"
        case .connecting: return "Connecting"
        case .working:
            if let activity, !activity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Working. \(activity)"
            }
            return "Working"
        case .waiting: return "Needs you"
        case .notConnected: return "Not connected"
        case .error: return "Something went wrong"
        case .listening: return "Listening"
        case .speaking: return "Speaking"
        }
    }

    /// A state that VoiceOver announces when the mark changes to it. The other changes stay quiet,
    /// so a mark that breathes and blinks does not talk.
    var announces: Bool { self == .waiting || self == .error }

    /// How long an error shows before the mark falls back to the next state in the order.
    static let errorHold: TimeInterval = 4

    /// Picks one state from the signals. When more than one applies, the first in this order wins:
    /// voice, not connected, error, waiting for you, working, connecting, warming up, idle.
    static func resolve(_ signals: AgentSignals) -> AgentMood {
        if let voice = signals.voice {
            return voice == .listening ? .listening : .speaking
        }
        if signals.link == .offline { return .notConnected }
        if let errorAt = signals.errorAt {
            let age = signals.now.timeIntervalSince(errorAt)
            if age >= 0, age < errorHold { return .error }
        }
        if signals.link == .needsLogin || signals.needsYou { return .waiting }
        if signals.working { return .working }
        if signals.link == .connecting { return .connecting }
        if signals.primaryModelReady == false { return .warmingUp }
        return .idle
    }
}

/// The plain inputs of `AgentMood.resolve`. They are values, not the model types of either edition,
/// so the public edition compiles this without the Home-only code. Each caller maps its own types:
///
/// - `link`: `ConnectionStatus` (see `init(_:)` below); in Kessik Home also `AssistantLink.state`
///   (`.failed` is `.offline`, `.connecting` is `.connecting`); in the public edition
///   `AgentChatModel.phase` (`.noAgent` and `.off` are `.offline`, `.checking` is `.connecting`).
/// - `needsYou`: a card that is `proposed` or `waiting`, a waiting job, a session in `needsInput`.
/// - `working`: a turn runs (`ChatView.thinking`, `Turn.isRunning`, `AgentChatModel.sending`).
/// - `errorAt`: when the last turn or request failed. The error shows for `AgentMood.errorHold`.
/// - `primaryModelReady`: the `health` verb's `primaryModel`; `nil` while not yet known.
/// - `voice`: set by voice mode only.
struct AgentSignals: Equatable {
    enum Link: Equatable {
        case connected
        case connecting
        case needsLogin
        case offline
    }

    enum Voice: Equatable {
        case listening
        case speaking
    }

    var link: Link = .connected
    var needsYou = false
    var working = false
    var errorAt: Date?
    var primaryModelReady: Bool?
    var voice: Voice?
    var now = Date()
}

extension AgentSignals.Link {
    /// The app-wide connection status as a link state. Phone offline and Mac not answering are
    /// both "not connected"; a missing login is "needs you".
    init(_ status: ConnectionStatus) {
        switch status {
        case .connected: self = .connected
        case .connecting: self = .connecting
        case .needsLogin: self = .needsLogin
        case .phoneOffline, .macNotAnswering: self = .offline
        }
    }
}
