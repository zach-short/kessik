import Foundation

struct CalmAction {
    enum Role { case primary, plain }

    var title: String
    var role: Role = .primary
    var run: () -> Void

    init(_ title: String, role: Role = .primary, run: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.run = run
    }

    init(title: String, role: Role = .primary, run: @escaping () -> Void) {
        self.init(title, role: role, run: run)
    }
}

enum PageState {
    case ready(String)
    case loading(String)
    case empty(String, CalmAction?)
    case offline(String, CalmAction?)
    case error(String, CalmAction?)

    enum Kind: Equatable { case ready, loading, empty, offline, error }

    var kind: Kind {
        switch self {
        case .ready: .ready
        case .loading: .loading
        case .empty: .empty
        case .offline: .offline
        case .error: .error
        }
    }

    var sentence: String {
        switch self {
        case .ready(let text), .loading(let text): text
        case .empty(let text, _), .offline(let text, _), .error(let text, _): text
        }
    }

    var action: CalmAction? {
        switch self {
        case .ready, .loading: nil
        case .empty(_, let action), .offline(_, let action), .error(_, let action): action
        }
    }

    static func pick(offline: Bool = false, offlineText: String = "", offlineAction: CalmAction? = nil,
                     loading: Bool, loadingText: String,
                     failed: Bool, errorText: String, errorAction: CalmAction? = nil,
                     isEmpty: Bool, emptyText: String, emptyAction: CalmAction? = nil,
                     readyText: String) -> PageState {
        if offline { return .offline(offlineText, offlineAction) }
        if loading { return .loading(loadingText) }
        if failed { return .error(errorText, errorAction) }
        if isEmpty { return .empty(emptyText, emptyAction) }
        return .ready(readyText)
    }
}
