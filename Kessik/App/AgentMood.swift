import Foundation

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

    var announces: Bool { self == .waiting || self == .error }

    static let errorHold: TimeInterval = 4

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
    init(_ status: ConnectionStatus) {
        switch status {
        case .connected: self = .connected
        case .connecting: self = .connecting
        case .needsLogin: self = .needsLogin
        case .phoneOffline, .macNotAnswering: self = .offline
        }
    }
}
