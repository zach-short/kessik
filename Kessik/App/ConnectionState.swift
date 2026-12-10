import Foundation
import Observation
import SwiftUI

/// The one answer to "can the app reach the Mac?". It comes from the liveness checks that
/// `RootView` already runs (the Sessions link, the phone's network path) and feeds the sentence
/// of every `PageHeader`. A page shows the connection only when something is wrong; while the
/// Mac is reachable the page keeps its own sentence (design 6.1 and review A13).
enum ConnectionStatus: Equatable {
    /// The Mac answers.
    case connected
    /// A login runs now.
    case connecting
    /// No login yet, or the user disconnected.
    case needsLogin
    /// The phone has no network.
    case phoneOffline
    /// The phone has a network and the Mac does not answer.
    case macNotAnswering

    /// Health shows only when something is wrong. While a login runs, nothing is wrong yet.
    var isProblem: Bool {
        switch self {
        case .connected, .connecting: false
        case .needsLogin, .phoneOffline, .macNotAnswering: true
        }
    }

    /// The one calm sentence for a status that is not connected. It holds no raw error, no
    /// hostname and no IP address (design 6.1, rule 8). `nil` when the Mac answers.
    var sentence: String? {
        switch self {
        case .connected: nil
        case .connecting: "Connecting to Mac..."
        case .needsLogin: "Mac is not connected. Enter the password to start."
        case .phoneOffline: "This phone is offline. Connect to Wi-Fi or cellular."
        case .macNotAnswering: "Mac did not answer. It can be asleep or off the network."
        }
    }

    /// Derives the status from the link state and the phone's network. A phone with no network
    /// is the reason whenever the Mac is not connected, so it wins over a failed login.
    static func derive(link: MacLink.State, phoneOnline: Bool) -> ConnectionStatus {
        switch link {
        case .connected: return .connected
        case .connecting: return .connecting
        case .needsPassword: return phoneOnline ? .needsLogin : .phoneOffline
        case .failed: return phoneOnline ? .macNotAnswering : .phoneOffline
        }
    }
}

/// The shared connection status. `RootView` keeps it current from the liveness checks, and any
/// page reads it from the environment.
@MainActor
@Observable
final class ConnectionState {
    private(set) var status: ConnectionStatus

    init(status: ConnectionStatus = .needsLogin) { self.status = status }

    func update(link: MacLink.State, phoneOnline: Bool) {
        let next = ConnectionStatus.derive(link: link, phoneOnline: phoneOnline)
        if next != status { status = next }
    }

    /// True when a page or a card about health should show itself.
    var showsHealth: Bool { status.isProblem }

    /// The state for a page header. While the Mac answers, the page's own state (`ready`) is
    /// returned as given. When it does not, the one connection sentence takes its place, so the
    /// header never shows a connection problem and the page's own sentence together.
    func pageState(ready: PageState) -> PageState {
        guard let sentence = status.sentence else { return ready }
        switch status {
        case .connecting: return .loading(sentence)
        case .needsLogin, .phoneOffline: return .offline(sentence, nil)
        default: return .error(sentence, nil)
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    /// A header whose sentence is the page's own while the Mac answers and the one connection
    /// sentence when it does not.
    init(title: String, connection: ConnectionState, ready: PageState) {
        self.init(title: title, state: connection.pageState(ready: ready))
    }
}

extension PageHeader {
    init(title: String, connection: ConnectionState, ready: PageState, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(title: title, state: connection.pageState(ready: ready), trailing: trailing)
    }
}
