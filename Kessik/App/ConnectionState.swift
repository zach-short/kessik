import Foundation
import Observation
import SwiftUI

enum ConnectionStatus: Equatable {
    case connected
    case connecting
    case needsLogin
    case phoneOffline
    case macNotAnswering

    var isProblem: Bool {
        switch self {
        case .connected, .connecting: false
        case .needsLogin, .phoneOffline, .macNotAnswering: true
        }
    }

    var sentence: String? {
        switch self {
        case .connected: nil
        case .connecting: "Connecting to Mac..."
        case .needsLogin: "Mac is not connected. Enter the password to start."
        case .phoneOffline: "This phone is offline. Connect to Wi-Fi or cellular."
        case .macNotAnswering: "Mac did not answer. It can be asleep or off the network."
        }
    }

    static func derive(link: MacLink.State, phoneOnline: Bool) -> ConnectionStatus {
        switch link {
        case .connected: return .connected
        case .connecting: return .connecting
        case .needsPassword: return phoneOnline ? .needsLogin : .phoneOffline
        case .failed: return phoneOnline ? .macNotAnswering : .phoneOffline
        }
    }
}

@MainActor
@Observable
final class ConnectionState {
    private(set) var status: ConnectionStatus

    init(status: ConnectionStatus = .needsLogin) { self.status = status }

    func update(link: MacLink.State, phoneOnline: Bool) {
        let next = ConnectionStatus.derive(link: link, phoneOnline: phoneOnline)
        if next != status { status = next }
    }

    var showsHealth: Bool { status.isProblem }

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
    init(title: String, connection: ConnectionState, ready: PageState) {
        self.init(title: title, state: connection.pageState(ready: ready))
    }
}

extension PageHeader {
    init(title: String, connection: ConnectionState, ready: PageState, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(title: title, state: connection.pageState(ready: ready), trailing: trailing)
    }
}
