import Foundation
import Observation
import SwiftTerm

@MainActor
@Observable
final class ScreenWatch {
    private(set) var menu: ClaudeMenu?
    private(set) var showingSetup = false
    private(set) var inHistory = false

    @ObservationIgnored weak var terminal: TerminalView?
    @ObservationIgnored private let session: SSHSession
    @ObservationIgnored private var pendingRead: Task<Void, Never>?
    @ObservationIgnored private var swipedUp = false
    @ObservationIgnored private(set) var outputCount = 0

    init(session: SSHSession) {
        self.session = session
    }

    func screenChanged() {
        outputCount &+= 1
        pendingRead?.cancel()
        pendingRead = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            self?.read()
        }
    }

    func didSwipeUp() {
        swipedUp = true
    }

    /// Sends "q", which closes tmux copy mode in both its key tables, so the next keys reach
    /// Claude and the newest output comes back.
    func leaveHistory() {
        guard inHistory else { return }
        inHistory = false
        swipedUp = false
        session.send("q")
    }

    func choose(_ option: ClaudeMenu.Option) {
        guard let menu else { return }
        leaveHistory()
        session.send(menu.keys(for: option))
        self.menu = nil
    }

    func dismissSetup() {
        guard showingSetup, !inHistory, terminal != nil, session.state == .connected else { return }
        read()
        guard showingSetup, !inHistory else { return }
        session.send([0x1b])
    }

    private func read() {
        guard let terminal = terminal?.getTerminal() else { return }
        let lines = (0..<terminal.rows).map { row in
            terminal.getLine(row: row)?.translateToString(trimRight: true) { cell in
                // A cell nothing was written to reads as NUL. tmux crosses blank runs with cursor
                // moves, so the gap in "❯ 1. Red" can be NUL, which the menu pattern would miss.
                let character = terminal.getCharacter(for: cell)
                return character == "\0" ? " " : character
            } ?? ""
        }
        let setup = ClaudeSetup.visible(lines)
        if showingSetup != setup { showingSetup = setup }
        let menu = setup ? nil : ClaudeMenu(screen: lines)
        if menu != self.menu { self.menu = menu }

        let history = swipedUp && Self.showsPosition(lines.first ?? "")
        if inHistory, !history { swipedUp = false }
        if history != inHistory { inHistory = history }
    }

    private static let positionPattern = #/\[\d+\/\d+\](?: \([^)]*\))?$/#

    private static func showsPosition(_ top: String) -> Bool {
        top.firstMatch(of: positionPattern) != nil
    }
}
