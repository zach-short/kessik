import Foundation

/// One action a page or a state offers. A card or a sheet holds at most one `.primary` action;
/// the rest are `.plain`.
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

    /// The labeled form, as the design writes it.
    init(title: String, role: Role = .primary, run: @escaping () -> Void) {
        self.init(title, role: role, run: run)
    }
}

/// The one state of a page. A page is in exactly one of these at a time, so it never shows a
/// spinner and an error together. Each case holds one calm sentence for the page header or the
/// page body; the sentence never holds a raw error, a hostname or an IP address.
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

    /// The one sentence for this state.
    var sentence: String {
        switch self {
        case .ready(let text), .loading(let text): text
        case .empty(let text, _), .offline(let text, _), .error(let text, _): text
        }
    }

    /// The one action for this state, if it has one. Ready and loading have none.
    var action: CalmAction? {
        switch self {
        case .ready, .loading: nil
        case .empty(_, let action), .offline(_, let action), .error(_, let action): action
        }
    }

    /// Picks the one state from the flags a page keeps today (`isLoading`, `loadError` and an
    /// empty list). The order is: offline, then loading (a new try runs now, so an old error is
    /// stale), then error, then empty, then ready. The page gives each sentence; this function
    /// never shows the text of `error` itself.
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
