import SwiftUI

struct AssistantListAccount: Hashable {
    let id: UUID?
    let address: String?
    let jump: JumpHost?
    let kind: Host.Kind?
    let deskProgram: String?
    let user: String

    init(_ mac: Host?, _ user: String) {
        id = mac?.id
        address = mac?.address
        jump = mac?.jump
        kind = mac?.effectiveKind
        deskProgram = mac?.customDeskProgram
        self.user = user
    }
}

enum ListReadState: String, Equatable {
    case checking
    case live
    case old
    case partial
    case failed
    case empty
}

enum ListReadRecovery: String, Equatable {
    case none
    case wait
    case readAgain
    case chooseMac

    static let commands: Set<String> = ["jobs", "tasks", "archived-jobs"]

    init(_ state: ListReadState, reading: Bool, mac: Bool) {
        switch state {
        case .live, .empty: self = .none
        case .checking: self = .wait
        case .old, .partial, .failed: self = !mac ? .chooseMac : reading ? .wait : .readAgain
        }
    }
}

struct ListReadHistory: Equatable {
    struct Signal: Equatable {
        var loaded: Bool
        var reading: Bool
        var failure: String?
    }

    private(set) var account: AssistantListAccount?
    private(set) var lastGood: Date?
    private(set) var failures = 0
    private var loadedAtStart = false

    mutating func observe(_ old: Signal, _ new: Signal, account: AssistantListAccount, now: Date) {
        if account != self.account { self = ListReadHistory(); self.account = account }
        if new.reading, !old.reading { loadedAtStart = old.loaded }
        let finished = old.reading && !new.reading
        let failedAtRest = !old.reading && !new.reading && new.failure != nil && new.failure != old.failure
        let loadedAtRest = !old.reading && !new.reading && !old.loaded && new.loaded && new.failure == nil
        guard finished || failedAtRest || loadedAtRest else { return }
        if new.failure == nil {
            if new.loaded { lastGood = now; failures = 0 }
        } else {
            failures += 1
            if failedAtRest { loadedAtStart = old.loaded }
        }
    }

    func state(_ signal: Signal, rows: Int) -> ListReadState {
        let partial = signal.loaded && !loadedAtStart && (signal.failure != nil || failures > 0)
        if signal.failure != nil || (failures > 0 && signal.reading) {
            if !signal.loaded { return signal.failure == nil ? .checking : .failed }
            return partial ? .partial : .old
        }
        if !signal.loaded { return .checking }
        if rows == 0 { return signal.reading ? .checking : .empty }
        return .live
    }

    static func ago(_ date: Date, now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date))) / 60
        func unit(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s") ago" }
        if minutes < 1 { return "less than a minute ago" }
        if minutes < 60 { return unit(minutes, "minute") }
        if minutes < 1440 { return unit(minutes / 60, "hour") }
        return unit(minutes / 1440, "day")
    }

    func since(_ state: ListReadState) -> Date? {
        state == .old || state == .partial ? lastGood : nil
    }
}

struct ListReadStatus: View {
    let name: String
    let loaded: Bool
    let reading: Bool
    let failure: String?
    var saved = false
    var state: ListReadState?
    var since: Date?
    var failures = 0
    var mac = true
    let retry: () -> Void

    @ViewBuilder var body: some View {
        if let state, state == .old || state == .partial || state == .failed {
            judged(state)
        } else if let failure {
            let title = loaded
                ? (saved ? "Review saved. " : "") + "These \(name) may be out of date."
                : "Could not load \(name)"
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Label(title, systemImage: "exclamationmark.triangle")
                    .font(.appHeadline)
                    .foregroundStyle(Theme.warning)
                Text(verbatim: failure)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                Button("Try again", action: retry)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(reading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
            .card()
        } else if !loaded {
            SkeletonRows()
        } else if reading {
            Notice("Updating \(name)...", icon: "arrow.clockwise", tone: .info)
        }
    }

    private func judged(_ state: ListReadState) -> some View {
        let recovery = ListReadRecovery(state, reading: reading, mac: mac)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Label(Self.title(state, name: name), systemImage: "exclamationmark.triangle")
                .font(.appHeadline)
                .foregroundStyle(Theme.warning)
            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text(verbatim: Self.detail(state, name: name, since: since, failures: failures,
                                           reading: reading, now: context.date))
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textPrimary)
            }
            if let failure {
                Text(verbatim: failure)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            if recovery != .chooseMac {
                Button(reading ? "Checking..." : "Try again", action: retry)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(recovery != .readAgain)
                    .accessibilityHint("Reads the \(name) again. Nothing on your Mac changes.")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .card()
        .accessibilityElement(children: .contain)
    }

    static func title(_ state: ListReadState, name: String) -> String {
        switch state {
        case .failed: "Could not load \(name)"
        case .partial: "Personal notes did not load"
        default: "These \(name) may be out of date."
        }
    }

    static func detail(_ state: ListReadState, name: String, since: Date?, failures: Int, reading: Bool,
                       now: Date) -> String {
        var parts = [String]()
        switch state {
        case .failed:
            parts.append("Nothing is shown because no read has worked yet. This does not mean you have no \(name).")
        case .partial:
            parts.append("Agent tasks are current. Personal notes may be missing or out of date.")
        default:
            parts.append(since.map { "Shown from the last read, \(ListReadHistory.ago($0, now: now))." }
                         ?? "Shown from an earlier read.")
            parts.append("Anything may have changed since. Changes need your Mac to answer.")
        }
        if failures > 1 { parts.append("\(failures) reads in a row failed.") }
        if reading { parts.append("Checking again now.") }
        return parts.joined(separator: " ")
    }
}
