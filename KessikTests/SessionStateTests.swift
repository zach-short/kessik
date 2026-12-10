import XCTest
@testable import Kessik

/// Item 61: the state of each session, from agent-status files and then from the pane's screen.
/// All data is synthetic.
final class SessionStateTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("SessionStateTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func fixture(_ name: String, _ text: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func read(_ url: URL) -> Result<AgentStatus, AgentStatus.Problem> {
        AgentStatus.read(at: url)
    }

    // MARK: One agent-status file

    func testBusyIsWorking() throws {
        let url = try fixture("busy.json", #"{"session":"s1","state":"busy","time":1700000000,"cwd":"/tmp/app","pids":[501,500,400],"agent":501}"#)

        let status = try read(url).get()

        XCTAssertEqual(status.state, .working)
        XCTAssertEqual(status.pids, [501, 500, 400])
        XCTAssertEqual(status.changed, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(status.cwd, "/tmp/app")
    }

    func testWaitingIsNeedsInput() throws {
        let url = try fixture("waiting.json", #"{"state":"waiting","pids":[600]}"#)
        XCTAssertEqual(try read(url).get().state, .needsInput)
    }

    func testDoneIsYourTurn() throws {
        let url = try fixture("done.json", #"{"state":"done","pids":[700]}"#)
        XCTAssertEqual(try read(url).get().state, .yourTurn)
    }

    func testMissingFile() {
        XCTAssertEqual(read(folder.appendingPathComponent("none.json")), .failure(.missing))
    }

    func testLinkIsRefused() throws {
        let target = try fixture("target.json", #"{"state":"busy"}"#)
        let link = folder.appendingPathComponent("link.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        XCTAssertEqual(read(link), .failure(.link))
    }

    func testOversizedFileIsRefused() throws {
        let padding = String(repeating: "a", count: AgentStatus.sizeCap)
        let url = try fixture("big.json", #"{"state":"busy","pad":"\#(padding)"}"#)

        XCTAssertEqual(read(url), .failure(.tooLarge))
    }

    func testAFolderIsNotAFile() throws {
        let inner = folder.appendingPathComponent("dir.json")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: false)
        XCTAssertEqual(read(inner), .failure(.notAFile))
    }

    func testOnlyTheThreeStateWordsCount() {
        for word in ["Busy", "idle", "", "waiting ", "rm -rf"] {
            XCTAssertEqual(AgentStatus.parse(Data(#"{"state":"\#(word)"}"#.utf8)), .failure(.badState), word)
        }
        XCTAssertEqual(AgentStatus.parse(Data(#"{"state":1}"#.utf8)), .failure(.badState))
        XCTAssertEqual(AgentStatus.parse(Data(#"{"pids":[1]}"#.utf8)), .failure(.badState))
        XCTAssertEqual(AgentStatus.parse(Data("not json".utf8)), .failure(.notJSON))
        XCTAssertEqual(AgentStatus.parse(Data(#"["busy"]"#.utf8)), .failure(.notJSON))
    }

    func testUnknownKeysAndBadTypesAreDropped() throws {
        let data = Data(#"{"state":"done","pids":[12,"13",true,1.5,0,14],"time":"soon","cwd":7,"new":{"x":1}}"#.utf8)

        let status = try AgentStatus.parse(data).get()

        XCTAssertEqual(status.state, .yourTurn)
        XCTAssertEqual(status.pids, [12, 14])
        XCTAssertNil(status.changed)
        XCTAssertNil(status.cwd)
    }

    func testSessionIDs() {
        XCTAssertTrue(AgentStatus.isSessionID("54ffc2d4-4af9-4089-b9f2-6f5b324385c9"))
        XCTAssertTrue(AgentStatus.isSessionID("local_34bfcc9a"))
        XCTAssertFalse(AgentStatus.isSessionID(""))
        XCTAssertFalse(AgentStatus.isSessionID("../x"))
        XCTAssertFalse(AgentStatus.isSessionID("a b"))
        XCTAssertFalse(AgentStatus.isSessionID("a;rm"))
        XCTAssertFalse(AgentStatus.isSessionID(String(repeating: "a", count: 129)))
    }

    // MARK: The command output and the join

    private func b64(_ text: String) -> String { Data(text.utf8).base64EncodedString() }

    private func stateOutput(folder: Bool, files: [String] = []) -> String {
        ([
            "/Users/me",
            "L 1:0:1700000300:waits:/Users/me/a",
            "L 1:1:1700000200:works:/Users/me/b",
            "L 1:0:1700000100:shell:/Users/me",
            "L 2:0:1700000050:nested:/Users/me/c",
            "P 11:100:waits:claude",
            "P 11:200:works:2.1.301",
            "P 11:300:shell:zsh",
            "P 10:410:nested:claude",
            "P 11:400:nested:zsh",
            "C 100 sid-a",
            "C 200 sid-b",
        ] + (folder ? [Tmux.agentStatusMarker] + files : [Tmux.noAgentStatusMarker])).joined(separator: "\n")
    }

    func testJoinByClaudeIDAndByParentPid() {
        let output = stateOutput(folder: true, files: [
            "F sid-a " + b64(#"{"state":"waiting","pids":[100]}"#),
            "F sid-b " + b64(#"{"state":"busy","pids":[200],"time":1700000400}"#),
            // Claude under the shell of pane 410: only the pids join finds it.
            "F sid-c " + b64(#"{"state":"done","pids":[999,410,1]}"#),
        ])

        let sessions = SessionStateReader.join(SessionStateReader.parse(output), screens: nil)
        let byName = Dictionary(uniqueKeysWithValues: sessions.map { ($0.name, $0.status) })

        XCTAssertEqual(sessions.map(\.name), ["waits", "works", "shell", "nested"])
        XCTAssertEqual(byName["waits"]?.state, .needsInput)
        XCTAssertEqual(byName["waits"]?.source, .agentStatus)
        XCTAssertEqual(byName["works"]?.state, .working)
        XCTAssertEqual(byName["works"]?.changed, Date(timeIntervalSince1970: 1_700_000_400))
        XCTAssertEqual(byName["shell"]?.state, .shell)
        XCTAssertEqual(byName["nested"]?.state, .yourTurn)
        XCTAssertEqual(sessions.first?.path, "~/a")
    }

    /// The Mac drops a file whose agent pid is dead, so the app sees no file: a crashed Claude
    /// whose shell pid stays in the old file gives no state, and a shell pane is never Working.
    func testAStaleFileGivesNoState() {
        let live = SessionStateReader.join(SessionStateReader.parse(stateOutput(folder: true, files: [
            "F sid-c " + b64(#"{"state":"busy","pids":[999,410,1],"agent":999}"#),
        ])), screens: nil)
        XCTAssertEqual(live.first { $0.name == "nested" }?.status.state, .working)

        // The same file, left out because its agent pid no longer runs.
        let stale = SessionStateReader.join(SessionStateReader.parse(stateOutput(folder: true)), screens: nil)
        XCTAssertEqual(stale.first { $0.name == "nested" }?.status, .unknown)
    }

    func testAShellPaneInAFilesParentListIsNotWorking() {
        // Pane 300 is a plain shell; an old file still lists its pid as a parent.
        let sessions = SessionStateReader.join(SessionStateReader.parse(stateOutput(folder: true, files: [
            "F sid-old " + b64(#"{"state":"busy","pids":[777,300,1],"agent":777}"#),
        ])), screens: nil)
        XCTAssertEqual(sessions.first { $0.name == "shell" }?.status, SessionStatus(state: .shell, source: .none))
    }

    func testFallbackShellWithANumberedListIsAShell() {
        let snapshot = SessionStateReader.parse(stateOutput(folder: false))
        let screens = SessionStateReader.parseScreens("K 300 " + b64(menuScreen))
        let sessions = SessionStateReader.join(snapshot, screens: screens)
        XCTAssertEqual(sessions.first { $0.name == "shell" }?.status, SessionStatus(state: .shell, source: .pane))
    }

    func testFallbackShellPaneBesideAClaudePaneIsNotNeedsInput() {
        // The nested session's active pane 400 is a shell showing a numbered list; pane 410 runs Claude.
        let snapshot = SessionStateReader.parse(stateOutput(folder: false))
        let sessions = SessionStateReader.join(snapshot, screens: SessionStateReader.parseScreens("K 400 " + b64(menuScreen)))
        XCTAssertEqual(sessions.first { $0.name == "nested" }?.status, .unknown)
    }

    func testAReusedPidInAShellPaneTakesNoOldState() {
        // An old ~/.claude/sessions file names pane 300's pid, but pane 300 now runs a shell.
        let output = stateOutput(folder: true, files: ["F sid-x " + b64(#"{"state":"waiting","pids":[300]}"#)])
            .replacingOccurrences(of: "C 200 sid-b", with: "C 200 sid-b\nC 300 sid-x")
        let snapshot = SessionStateReader.parse(output)
        XCTAssertEqual(snapshot.claudeIDs[300], "sid-x")
        XCTAssertNotNil(snapshot.statusFiles?["sid-x"])
        XCTAssertEqual(SessionStateReader.join(snapshot, screens: nil).first { $0.name == "shell" }?.status, .unknown)
    }

    func testAClaudePaneWithoutAFileIsUnknown() {
        let sessions = SessionStateReader.join(SessionStateReader.parse(stateOutput(folder: true)), screens: nil)
        XCTAssertEqual(sessions.first { $0.name == "waits" }?.status, .unknown)
        XCTAssertEqual(sessions.first { $0.name == "shell" }?.status.state, .shell)
    }

    func testHostileLinesAreSkipped() {
        let output = stateOutput(folder: true, files: [
            "F ../etc/x " + b64(#"{"state":"busy","pids":[300]}"#),
            "F sid-a not-base64!!",
            "F sid-b " + b64(#"{"state":"sleeping","pids":[200]}"#),
            "F sid-big " + b64(#"{"state":"busy","pids":[300],"p":""# + String(repeating: "a", count: AgentStatus.sizeCap) + #""}"#),
            "C 300 ;reboot",
            "P xx:abc:shell:zsh",
        ])

        let snapshot = SessionStateReader.parse(output)

        XCTAssertEqual(snapshot.statusFiles, [:])
        XCTAssertNil(snapshot.claudeIDs[300])
        XCTAssertEqual(snapshot.panes.count, 5)
        XCTAssertEqual(SessionStateReader.join(snapshot, screens: nil).first { $0.name == "shell" }?.status.state, .shell)
    }

    func testNoTmux() {
        let snapshot = SessionStateReader.parse("/Users/me\n\(Tmux.noTmuxMarker)")
        XCTAssertTrue(snapshot.noTmux)
        XCTAssertNil(snapshot.statusFiles)
    }

    // MARK: The pane fallback

    private let menuScreen = """
        Do you want to make this edit to notes.txt?
        ❯ 1. Yes
          2. Yes, and allow all edits this session
          3. No

        Esc to cancel · Tab to amend


        """

    private let promptScreen = """
        ⏺ The tests pass.

        ────────────────────────────
        ❯
        ────────────────────────────
          ? for shortcuts
        """

    func testFallbackMenuIsNeedsInput() {
        let snapshot = SessionStateReader.parse(stateOutput(folder: false))
        XCTAssertNil(snapshot.statusFiles)
        let screens = SessionStateReader.parseScreens(["K 100 " + b64(menuScreen), "K 200 " + b64(promptScreen),
                                                       "K 300 " + b64("me@mac ~ %")].joined(separator: "\n"))

        let sessions = SessionStateReader.join(snapshot, screens: screens)
        let byName = Dictionary(uniqueKeysWithValues: sessions.map { ($0.name, $0.status) })

        XCTAssertEqual(byName["waits"], SessionStatus(state: .needsInput, source: .pane))
        XCTAssertEqual(byName["works"], SessionStatus(state: .yourTurn, source: .pane))
        XCTAssertEqual(byName["shell"], SessionStatus(state: .shell, source: .pane))
        // No screen came back for the nested session's active pane, and another pane runs Claude.
        XCTAssertEqual(byName["nested"], .unknown)
    }

    func testFallbackScreenWithoutAMenu() {
        XCTAssertFalse(SessionStateReader.showsQuestion(SessionStateReader.screenLines(Data(promptScreen.utf8))))
        XCTAssertTrue(SessionStateReader.showsQuestion(SessionStateReader.screenLines(Data(menuScreen.utf8))))
        XCTAssertTrue(SessionStateReader.showsQuestion(["Do you trust the files in this folder?", "❯ Yes, I trust this folder"]))
    }

    func testScreenLinesDropTrailingBlanks() {
        XCTAssertEqual(SessionStateReader.screenLines(Data("a\nb\n\n   \n".utf8)), ["a", "b"])
    }

    // MARK: One Mac

    func testAMacThatDoesNotAnswerGivesAReasonNotAnError() async {
        struct Down: Error {}
        let mac = Host(name: "Studio", hostname: "studio.example", username: "me")

        let result = await SessionStateReader.read(mac: mac) { _ in throw Down() }

        XCTAssertEqual(result.macName, "Studio")
        guard case .notReachable(let reason) = result.outcome else { return XCTFail("expected notReachable") }
        XCTAssertEqual(reason, MacSessions.didNotAnswer)
        XCTAssertFalse(reason.contains("studio.example"))
    }

    func testThePaneCommandRunsOnlyWithoutAgentStatus() async {
        let mac = Host(name: "Mini", hostname: "mini.example", username: "me")
        var sent: [String] = []

        _ = await SessionStateReader.read(mac: mac) { command in
            sent.append(command)
            return self.stateOutput(folder: true)
        }
        XCTAssertEqual(sent, [Tmux.sessionStateCommand])

        sent = []
        let result = await SessionStateReader.read(mac: mac) { command in
            sent.append(command)
            return command == Tmux.sessionStateCommand ? self.stateOutput(folder: false) : "K 100 " + self.b64(self.menuScreen)
        }
        XCTAssertEqual(sent, [Tmux.sessionStateCommand, Tmux.paneScreenCommand])
        guard case .sessions(let sessions) = result.outcome else { return XCTFail("expected sessions") }
        XCTAssertEqual(sessions.first { $0.name == "waits" }?.status.state, .needsInput)
    }

    // MARK: The scripts

    func testScriptsReadOnlyAndCapped() {
        let script = Tmux.sessionStateScript
        XCTAssertTrue(script.contains(#"[ -f "$f" ] && [ ! -L "$f" ] || continue"#))
        XCTAssertTrue(script.contains("head -c 16385"))
        XCTAssertTrue(script.contains(Tmux.agentStatusMarker))
        XCTAssertTrue(script.contains(Tmux.noAgentStatusMarker))
        XCTAssertTrue(script.contains(Tmux.noTmuxMarker))
        XCTAssertTrue(Tmux.paneScreenScript.contains("tail -c 32768"))
        for text in [script, Tmux.paneScreenScript] {
            for word in ["rm ", "mv ", "kill-", "kill -9", "kill -s", "send-keys", ">>", "> "] {
                XCTAssertFalse(text.contains(word), word)
            }
        }
        // The only kill is the liveness test, after the number filter and before the count.
        XCTAssertEqual(script.components(separatedBy: "kill").count, 2)
        let filter = script.range(of: #"case "$a" in ''|*[!0-9]*|0|1) continue;; esac"#)
        let alive = script.range(of: #"kill -0 "$a" 2>/dev/null || continue"#)
        let count = script.range(of: "n=$((n+1))")
        XCTAssertNotNil(filter); XCTAssertNotNil(alive); XCTAssertNotNil(count)
        if let filter, let alive, let count {
            XCTAssertLessThan(filter.lowerBound, alive.lowerBound)
            XCTAssertLessThan(alive.lowerBound, count.lowerBound)
        }
    }
}
