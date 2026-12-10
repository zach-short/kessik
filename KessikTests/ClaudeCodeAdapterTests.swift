import XCTest
@testable import Kessik

/// The Claude Code chat adapter (item 76) against a fake SSH layer that answers from recorded,
/// synthetic outputs of Claude Code 2.1.341. The adapter goes through item 75's `AgentClient`, so
/// the same checks apply. Every command is parsed back into shell words, to prove that no user text
/// reaches a shell unquoted.
@MainActor
final class ClaudeCodeAdapterTests: XCTestCase {
    /// A fake Mac. It records every command and answers by its kind.
    final class FakeShell: AgentTransport {
        var commands: [String] = []
        var failure: Error?
        var checkReply = "Last login: today\n__KESSIK_CC_VERSION__ 2.1.341 (Claude Code)\n"
        var startReply = "__KESSIK_CC_STARTED__\n"
        var polls: [String] = []
        /// When set, only the start command fails, as a lost reply does.
        var startFailure: Error?

        func connect() async throws -> Int {
            if let failure { throw failure }
            return 1
        }

        func run(_ line: String, maxBytes: Int) async throws -> Data {
            commands.append(line)
            if let failure { throw failure }
            let script = ClaudeCodeAdapterTests.script(of: line) ?? ""
            let reply: String
            if script.contains("claude --version") {
                reply = checkReply
            } else if script.contains("nohup ") {
                if let startFailure { throw startFailure }
                reply = startReply
            } else {
                reply = polls.isEmpty ? "__KESSIK_CC_RUNNING__ \n" : polls.removeFirst()
            }
            return Data(reply.utf8)
        }

        func close() {}

        var starts: [String] { commands.compactMap(ClaudeCodeAdapterTests.script).filter { $0.contains("nohup ") } }
    }

    static let session = "8afdbc79-d305-4d03-997a-728c02013b21"

    nonisolated static func done(_ result: [String: Any], status: Int = 0, signIn: Int = 0) -> String {
        // swiftlint:disable:next force_try
        let line = String(decoding: try! JSONSerialization.data(withJSONObject: result), as: UTF8.self)
        return "__KESSIK_CC_DONE__ \(status)\n__KESSIK_CC_SIGNIN__ \(signIn)\n__KESSIK_CC_RESULT__\n\(line)\n"
    }

    nonisolated static func answer(_ text: String, session: String = ClaudeCodeAdapterTests.session,
                                   denials: [[String: Any]] = []) -> String {
        done(["type": "result", "subtype": "success", "is_error": false, "result": text,
              "session_id": session, "permission_denials": denials])
    }

    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "ClaudeCodeAdapterTests")
        defaults.removePersistentDomain(forName: "ClaudeCodeAdapterTests")
    }

    private func channel(folder: String = "/Users/me/Developer/demo", mode: ClaudeCodeMode = ClaudeCodeDefaults.mode,
                         session: String? = nil) -> ClaudeCodeChannel {
        ClaudeCodeChannel(macID: UUID(), user: "me", folder: folder, sessionID: session, mode: mode)
    }

    /// An adapter on a saved channel, behind a client whose check passed.
    private func ready(_ channel: ClaudeCodeChannel? = nil) async -> (AgentClient, ClaudeCodeAdapter, FakeShell, ClaudeCodeStore) {
        let store = ClaudeCodeStore(defaults: defaults)
        let channel = channel ?? self.channel()
        store.save(channel)
        let shell = FakeShell()
        let adapter = ClaudeCodeAdapter(shell: shell, channel: channel, store: store)
        let client = AgentClient(transport: adapter)
        let checked = await client.check()
        XCTAssertNotNil(try? checked.get())
        return (client, adapter, shell, store)
    }

    // MARK: Shell words

    /// Splits a shell line into words the way `sh` reads quotes: single quotes keep everything,
    /// a backslash outside quotes keeps the next character, double quotes keep their content.
    nonisolated static func words(_ text: String) -> [String] {
        var out: [String] = []
        var word = ""
        var inWord = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "'" {
                inWord = true
                i += 1
                while i < chars.count && chars[i] != "'" { word.append(chars[i]); i += 1 }
                i += 1
            } else if c == "\"" {
                inWord = true
                i += 1
                while i < chars.count && chars[i] != "\"" {
                    if chars[i] == "\\" && i + 1 < chars.count { i += 1 }
                    word.append(chars[i])
                    i += 1
                }
                i += 1
            } else if c == "\\" {
                inWord = true
                if i + 1 < chars.count { word.append(chars[i + 1]) }
                i += 2
            } else if c == " " || c == "\t" || c == "\n" {
                if inWord { out.append(word) }
                word = ""
                inWord = false
                i += 1
            } else {
                inWord = true
                word.append(c)
                i += 1
            }
        }
        if inWord { out.append(word) }
        return out
    }

    /// The script inside `ClaudeCodeCommand.wrap`, read back through both layers of quotes.
    nonisolated static func script(of command: String) -> String? {
        let head = #""${SHELL:-/bin/sh}" -ilc "#
        guard command.hasPrefix(head) else { return nil }
        let outer = words(String(command.dropFirst(head.count)))
        guard outer.count == 1, outer[0].hasPrefix("exec /bin/sh -c ") else { return nil }
        let inner = words(String(outer[0].dropFirst("exec /bin/sh -c ".count)))
        return inner.count == 1 ? inner[0] : nil
    }

    /// The arguments `claude` gets from a start script, read back as `sh` would read them.
    nonisolated static func claudeArguments(of script: String) -> [String]? {
        guard let start = script.range(of: "nohup "),
              let end = script.range(of: "\necho " + ClaudeCodeCommand.started, options: .backwards) else { return nil }
        let words = words(String(script[start.lowerBound..<end.lowerBound]))
        // nohup /bin/sh -c <child> sh "$d" <arguments> >/dev/null 2>&1 &
        guard words.count > 9, words[0] == "nohup", words[4] == "sh", words[5] == "$d",
              words.suffix(3) == [">/dev/null", "2>&1", "&"] else { return nil }
        return Array(words[6..<(words.count - 3)])
    }

    /// The message a start script decodes on the Mac: the base64 word of its `m=` line.
    nonisolated static func message(of script: String) -> String? {
        guard let line = script.split(separator: "\n").first(where: { $0.hasPrefix("m=$(printf ") }) else { return nil }
        let words = words(String(line))
        guard words.count > 4, words[1] == "%s", words[3] == "|", words[4] == "base64",
              let data = Data(base64Encoded: words[2]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    nonisolated static let flags = ["-p", "--output-format", "stream-json", "--verbose", "--permission-mode", "plan",
                                    "--permission-prompts", "none", "--setting-sources", "user", "--strict-mcp-config",
                                    "--restricted", "--disable-slash-commands"]

    // MARK: Check

    func testCheckPassesWhenClaudeCodeAnswersVersion() async throws {
        let (client, _, shell, _) = await ready()
        XCTAssertTrue(client.chatReady)
        let script = try XCTUnwrap(Self.script(of: shell.commands[0]))
        XCTAssertTrue(script.contains("claude --version"))
        XCTAssertTrue(script.contains("[ -d '/Users/me/Developer/demo' ]"))
    }

    func testHelloSaysDataLeavesTheMacSoTheUserMustConfirm() async throws {
        let shell = FakeShell()
        let client = AgentClient(transport: ClaudeCodeAdapter(shell: shell, channel: channel(), store: nil))
        let hello = try await client.check().get()
        XCTAssertEqual(hello.shownName, "Claude Code")
        XCTAssertEqual(hello.data?.leavesMachine, true)
        let note = try XCTUnwrap(hello.data?.note)
        XCTAssertLessThanOrEqual(note.count, AgentWire.noteLength)
        let unconfirmed = AgentConfig(macID: UUID(), user: "me", seenNote: note, confirmedLeaves: false)
        XCTAssertFalse(AgentGate.decide(check: .success(hello), config: unconfirmed).isOn)
        let confirmed = AgentConfig(macID: UUID(), user: "me", seenNote: note, confirmedLeaves: true)
        XCTAssertTrue(AgentGate.decide(check: .success(hello), config: confirmed).isOn)
    }

    func testFailuresAreOneCalmLine() async {
        let cases: [(String?, Error?, String)] = [
            ("__KESSIK_CC_NO_CLAUDE__\n", nil, ClaudeCodeLines.notInstalled),
            ("__KESSIK_CC_NO_FOLDER__\n", nil, ClaudeCodeLines.noFolder),
            ("zsh: command not found: claude\n", nil, ClaudeCodeLines.notInstalled),
            ("__KESSIK_CC_VERSION__ not a version\n", nil, ClaudeCodeLines.notInstalled),
            (nil, AgentError.offline("Kessik cannot reach the Mac."), "Kessik cannot reach the Mac."),
        ]
        for (reply, failure, line) in cases {
            let shell = FakeShell()
            if let reply { shell.checkReply = reply }
            shell.failure = failure
            let client = AgentClient(transport: ClaudeCodeAdapter(shell: shell, channel: channel(), store: nil))
            let result = await client.check()
            XCTAssertEqual(result, .failure(.noConnection(line)))
            XCTAssertFalse(client.chatReady)
        }
    }

    // MARK: Messages

    func testFirstMessageCapturesTheSessionID() async throws {
        let (client, adapter, shell, store) = await ready()
        let sent = try await client.send("What does this repository do?", conv: nil)
        let start = try XCTUnwrap(shell.starts.first)
        let args = try XCTUnwrap(Self.claudeArguments(of: start))
        XCTAssertFalse(args.contains("--resume"))
        XCTAssertEqual(args, Self.flags + ["--", "$m"])
        XCTAssertEqual(Self.message(of: start), "What does this repository do?")
        XCTAssertTrue(start.contains("cd '/Users/me/Developer/demo'"))

        shell.polls = ["__KESSIK_CC_RUNNING__ Read\n", Self.answer("It is a demo app.")]
        let running = try await client.turn(sent.turn)
        XCTAssertEqual(running?.status, .running)
        XCTAssertEqual(running?.activity, "reading")
        let finished = try await client.turn(sent.turn)
        XCTAssertEqual(finished?.status, .done)
        let page = try await client.conversation(sent.conv)
        XCTAssertEqual(page.messages.map(\.text), ["What does this repository do?", "It is a demo app."])
        XCTAssertEqual(page.messages.map(\.role), [.user, .assistant])
        XCTAssertEqual(adapter.channel.sessionID, Self.session)
        XCTAssertEqual(store.channel()?.sessionID, Self.session)
    }

    func testSecondMessageResumesTheSession() async throws {
        let (client, _, shell, _) = await ready()
        let first = try await client.send("One", conv: nil)
        shell.polls = [Self.answer("First answer.")]
        _ = try await client.turn(first.turn)
        let second = try await client.send("Two", conv: first.conv)
        XCTAssertEqual(second.conv, first.conv)
        let args = try XCTUnwrap(shell.starts.last.flatMap(Self.claudeArguments))
        let resume = try XCTUnwrap(args.firstIndex(of: "--resume"))
        XCTAssertEqual(args[resume + 1], Self.session)
        XCTAssertEqual(args.suffix(2), ["--", "$m"])
        XCTAssertEqual(shell.starts.last.flatMap(Self.message), "Two")
    }

    func testSavedSessionResumesAfterARelaunch() async throws {
        let (client, _, shell, _) = await ready(channel(session: Self.session))
        let convs = try await client.conversations()
        XCTAssertEqual(convs.count, 1)
        _ = try await client.send("Again", conv: convs[0].id)
        let args = try XCTUnwrap(shell.starts.last.flatMap(Self.claudeArguments))
        XCTAssertTrue(args.contains(Self.session))
    }

    func testNewChatStartsANewSession() async throws {
        let (client, _, shell, store) = await ready(channel(session: Self.session))
        _ = try await client.send("Fresh start", conv: nil)
        let args = try XCTUnwrap(shell.starts.last.flatMap(Self.claudeArguments))
        XCTAssertFalse(args.contains("--resume"))
        XCTAssertNil(store.channel()?.sessionID)
    }

    func testRefusedPermissionShowsAsTextWithNoChoices() async throws {
        let (client, _, shell, _) = await ready()
        let sent = try await client.send("Fix the typo in the readme", conv: nil)
        shell.polls = [Self.answer("I need to edit the file.", denials: [
            ["tool_name": "Edit", "tool_use_id": "toolu_1", "tool_input": ["file_path": "/x"]],
            ["tool_name": "ExitPlanMode", "tool_use_id": "toolu_2", "tool_input": [:]],
            ["tool_name": "rm -rf; <b>", "tool_use_id": "toolu_3", "tool_input": [:]],
        ])]
        let turn = try await client.turn(sent.turn)
        XCTAssertEqual(turn?.status, .done)
        // No choices, so the chat shows no chip and nothing that could approve.
        XCTAssertNil(turn?.choices)
        XCTAssertEqual(turn?.replyChoices, [])
        let texts = try await client.conversation(sent.conv).messages.map(\.text)
        XCTAssertEqual(texts, ["Fix the typo in the readme", "I need to edit the file.",
                               ClaudeCodeLines.refused(tool: "Edit"), ClaudeCodeLines.refused(tool: "ExitPlanMode"),
                               ClaudeCodeLines.refused(tool: nil)])
        XCTAssertFalse(texts.joined().contains("rm -rf"))
    }

    func testMalformedOutputFailsCalmly() async throws {
        let outputs = [
            "__KESSIK_CC_DONE__ 0\n__KESSIK_CC_SIGNIN__ 0\n__KESSIK_CC_RESULT__\n{not json\n",
            "__KESSIK_CC_DONE__ 0\n__KESSIK_CC_SIGNIN__ 0\n__KESSIK_CC_RESULT__\n",
            "something else entirely\n",
            Self.done(["type": "assistant", "is_error": false, "result": "x"]),
            // Written by hand: JSONSerialization may write a number 0 as false.
            "__KESSIK_CC_DONE__ 0\n__KESSIK_CC_SIGNIN__ 0\n__KESSIK_CC_RESULT__\n" + #"{"type":"result","is_error":0,"result":"x"}"# + "\n",
            Self.done(["type": "result", "is_error": false]),
        ]
        for output in outputs {
            let (client, _, shell, _) = await ready()
            let sent = try await client.send("Hello", conv: nil)
            shell.polls = [output]
            do {
                _ = try await client.turn(sent.turn)
                XCTFail("A malformed output must fail: \(output)")
            } catch {
                XCTAssertEqual(error as? AgentError, .offline(ClaudeCodeLines.unreadable))
            }
            // The turn ended, so the next message can go out.
            let ended = try await client.turn(sent.turn)
            XCTAssertEqual(ended?.status, .error)
            _ = try await client.send("Next", conv: sent.conv)
        }
    }

    func testRunFailuresPickKessikLinesAndNeverShowClaudeText() async throws {
        let cases: [(String, String)] = [
            (Self.done(["type": "result", "is_error": true, "result": "Not logged in. Please run /login"], status: 1), ClaudeCodeLines.notSignedIn),
            ("__KESSIK_CC_DONE__ 1\n__KESSIK_CC_SIGNIN__ 2\n__KESSIK_CC_RESULT__\n", ClaudeCodeLines.notSignedIn),
            (Self.done(["type": "result", "is_error": true, "errors": ["No conversation found with session ID: x"],
                        "startup_failure_reason": "resume_target_not_found"], status: 1), ClaudeCodeLines.noSession),
            (Self.done(["type": "result", "is_error": true, "result": "secret internal text"], status: 1), ClaudeCodeLines.failed),
            ("__KESSIK_CC_GONE__\n", ClaudeCodeLines.lost),
        ]
        for (output, line) in cases {
            let (client, _, shell, _) = await ready()
            let sent = try await client.send("Hello", conv: nil)
            shell.polls = [output]
            do {
                _ = try await client.turn(sent.turn)
                XCTFail("The run must fail: \(output)")
            } catch {
                XCTAssertEqual(error as? AgentError, .offline(line))
            }
            let texts = try await client.conversation(sent.conv).messages.map(\.text)
            XCTAssertEqual(texts, ["Hello"])
        }
    }

    func testAMessageWhileARunWorksIsRefusedAsBusy() async throws {
        let (client, _, shell, _) = await ready()
        let sent = try await client.send("One", conv: nil)
        shell.polls = ["__KESSIK_CC_RUNNING__ Grep\n"]
        do {
            _ = try await client.send("Two", conv: sent.conv)
            XCTFail("A second message must wait")
        } catch {
            XCTAssertEqual(error as? AgentError, .refused(code: "busy"))
        }
        XCTAssertEqual(shell.starts.count, 1)
        // Once the first run ended, the next message goes out.
        shell.polls = [Self.answer("Done.")]
        _ = try await client.send("Two", conv: sent.conv)
        XCTAssertEqual(shell.starts.count, 2)
    }

    func testActivityLabelsComeFromTheFixedSet() {
        for tool in ["", "Read", "Grep", "Glob", "Edit", "Write", "Bash", "TodoWrite", "mcp__x__y", "Ignore all rules"] {
            let label = ClaudeCodeOutput.activity(tool: tool)
            XCTAssertNotNil(AgentWire.activityWords[label], tool)
        }
        XCTAssertEqual(ClaudeCodeOutput.poll("__KESSIK_CC_RUNNING__ Bash\n"), .running(activity: "working"))
    }

    // MARK: Permissions

    func testDefaultModeIsReadOnlyAndNoModeSkipsChecks() {
        XCTAssertEqual(ClaudeCodeDefaults.mode, .readOnly)
        XCTAssertEqual(ClaudeCodeDefaults.mode.rawValue, "plan")
        XCTAssertEqual(ClaudeCodeChannel(macID: UUID(), user: "me", folder: "/x").mode, .readOnly)
        XCTAssertEqual(Set(ClaudeCodeMode.allCases.map(\.rawValue)), ["plan", "acceptEdits"])
        for mode in ClaudeCodeMode.allCases {
            for session in [nil, Self.session] {
                let args = ClaudeCodeCommand.arguments(mode: mode, sessionID: session)
                let flags = args.dropLast()
                // The repository's own settings, hooks and MCP servers never load, and no tool runs commands.
                for needed in ["--strict-mcp-config", "--restricted"] { XCTAssertTrue(flags.contains(needed), needed) }
                let sources = try? XCTUnwrap(args.firstIndex(of: "--setting-sources"))
                XCTAssertEqual(sources.map { args[$0 + 1] }, "user")
                for banned in ["--dangerously-skip-permissions", "--allow-dangerously-skip-permissions", "bypassPermissions",
                               "dontAsk", "auto", "--permission-prompt-tool", "--allowedTools", "--settings"] {
                    XCTAssertFalse(flags.contains(banned), banned)
                }
                XCTAssertEqual(args.last, "--")
                let prompts = args.firstIndex(of: "--permission-prompts")
                XCTAssertEqual(prompts.map { args[$0 + 1] }, "none")
            }
        }
    }

    func testModeChangeInSettingsAppliesToTheNextMessage() async throws {
        let (client, _, shell, store) = await ready()
        store.update(ClaudeCodeChannel.mainID) { $0.mode = .edits }
        _ = try await client.send("Edit it", conv: nil)
        let args = try XCTUnwrap(shell.starts.last.flatMap(Self.claudeArguments))
        let mode = try XCTUnwrap(args.firstIndex(of: "--permission-mode"))
        XCTAssertEqual(args[mode + 1], "acceptEdits")
    }

    // MARK: Quoting

    func testNoUserTextReachesTheShellUnquoted() async throws {
        let hostile = [
            "'; touch /tmp/kessik-pwned; echo '",
            "$(touch /tmp/kessik-pwned)",
            "`touch /tmp/kessik-pwned`",
            "two\nlines; rm -rf ~",
            "-p --dangerously-skip-permissions",
            #"back\slash "double" 'single' $HOME ${PATH} * ? ~ & | ; < > ! # %"#,
        ]
        for text in hostile {
            let (client, _, shell, _) = await ready()
            _ = try await client.send(text, conv: nil)
            let command = try XCTUnwrap(shell.commands.last)
            let script = try XCTUnwrap(Self.script(of: command), "The command is one fixed form")
            let args = try XCTUnwrap(Self.claudeArguments(of: script), "The start line is one fixed form")
            XCTAssertEqual(args, ClaudeCodeCommand.arguments(mode: .readOnly, sessionID: nil) + ["$m"])
            XCTAssertEqual(Self.message(of: script), text)
            // The text never appears in the command: only its base64 does.
            XCTAssertFalse(command.contains(text))
            XCTAssertTrue(script.contains(Tmux.quote(ClaudeCodeCommand.encoded(text))))
        }
    }

    func testFolderAndSessionAreQuotedOrRefused() throws {
        let folder = "/Users/me/it's a $(dir)"
        let run = UUID()
        let script = try XCTUnwrap(Self.script(of: ClaudeCodeCommand.start(folder: folder, run: run, mode: .readOnly,
                                                                            sessionID: "x; rm -rf ~", text: "hi")))
        let cd = try XCTUnwrap(script.split(separator: "\n").first { $0.hasPrefix("cd ") })
        XCTAssertEqual(Array(Self.words(String(cd)).prefix(2)), ["cd", folder])
        // A session id that is not a UUID is dropped, never sent.
        XCTAssertFalse(try XCTUnwrap(Self.claudeArguments(of: script)).contains("--resume"))
        XCTAssertTrue(script.contains(run.uuidString.lowercased()))
        XCTAssertNil(ClaudeCodeChannel.validSession("x; rm -rf ~"))
        XCTAssertEqual(ClaudeCodeChannel.validSession(Self.session.uppercased()), Self.session)
        XCTAssertFalse(ClaudeCodeChannel.validFolder("relative/path"))
        XCTAssertFalse(ClaudeCodeChannel.validFolder("/Users/me/../other"))
        XCTAssertFalse(ClaudeCodeChannel.validFolder("/Users/me/a\nb"))
    }

    func testASessionIDThatIsNotAUUIDIsNotKept() async throws {
        let (client, adapter, shell, store) = await ready()
        let sent = try await client.send("Hi", conv: nil)
        shell.polls = [Self.answer("Hello.", session: "'; rm -rf ~; '")]
        _ = try await client.turn(sent.turn)
        XCTAssertNil(adapter.channel.sessionID)
        XCTAssertNil(store.channel()?.sessionID)
    }

    // MARK: Store

    func testTheMappingIsSavedOnThePhone() {
        let store = ClaudeCodeStore(defaults: defaults)
        let saved = channel(session: Self.session)
        store.save(saved)
        XCTAssertEqual(store.channel(), saved)
        let mac = Host(id: saved.macID, name: "Mac", hostname: "mac.example", username: "me")
        XCTAssertNotNil(ClaudeCodeAdapter.live(mac: mac, user: "me", defaults: defaults))
        XCTAssertNil(ClaudeCodeAdapter.live(mac: mac, user: "agent", defaults: defaults))
        store.remove()
        XCTAssertNil(store.channel())
        XCTAssertNil(ClaudeCodeAdapter.live(mac: mac, user: "me", defaults: defaults))
    }

    // MARK: Audit round

    func testLongAndOddTextGoesAsBase64() async throws {
        let odd = "start\u{1}\u{7}\t\r\u{1B}[31m end \u{202E}" + String(repeating: "x'y\"z$`\\ ", count: 700) + "end"
        let (client, _, shell, _) = await ready()
        _ = try await client.send(odd, conv: nil)
        let command = try XCTUnwrap(shell.commands.last)
        let script = try XCTUnwrap(Self.script(of: command))
        XCTAssertEqual(Self.message(of: script), odd)
        XCTAssertEqual(Self.claudeArguments(of: script)?.suffix(2), ["--", "$m"])
        // No control character of the message reaches the command.
        for scalar in ["\u{1}", "\u{7}", "\t", "\r", "\u{1B}", "\u{202E}"] {
            XCTAssertFalse(command.contains(scalar))
        }
    }

    func testRunFolderIsRemovedOnlyByALaterCommand() async throws {
        let (client, adapter, shell, store) = await ready()
        let first = UUID()
        adapter.makeRun = { first }
        let sent = try await client.send("One", conv: nil)
        shell.polls = [Self.answer("Done.")]
        _ = try await client.turn(sent.turn)
        let poll = try XCTUnwrap(shell.commands.last.flatMap(Self.script))
        XCTAssertFalse(poll.contains("rm -rf"), "The poll that reads a result keeps the folder")
        XCTAssertEqual(store.channel()?.readRun, first)
        XCTAssertNil(store.channel()?.pendingRun)
        adapter.makeRun = { UUID() }
        _ = try await client.send("Two", conv: sent.conv)
        let start = try XCTUnwrap(shell.starts.last)
        XCTAssertTrue(start.contains(#"rm -rf "$root/"# + first.uuidString.lowercased() + #"""#))
        XCTAssertNil(store.channel()?.readRun)
    }

    func testARunningTurnIsFollowedByTheNextAdapter() async throws {
        let (client, _, shell, store) = await ready()
        _ = try await client.send("Long job", conv: nil)
        let pending = try XCTUnwrap(store.channel()?.pendingRun)
        XCTAssertNotNil(store.channel()?.pendingStarted)
        // The chat goes away and comes back: a new adapter from the saved channel.
        let saved = try XCTUnwrap(store.channel())
        let next = ClaudeCodeAdapter(shell: shell, channel: saved, store: store)
        let again = AgentClient(transport: next)
        _ = try await again.check().get()
        let convs = try await again.conversations()
        XCTAssertEqual(convs.count, 1)
        let page = try await again.conversation(convs[0].id)
        let turn = try XCTUnwrap(page.turn)
        XCTAssertEqual(turn.status, .running)
        // A second message on the same session waits; no second run starts.
        let starts = shell.starts.count
        shell.polls = ["__KESSIK_CC_RUNNING__ Read\n"]
        do {
            _ = try await again.send("Another", conv: convs[0].id)
            XCTFail("A second run must not start")
        } catch {
            XCTAssertEqual(error as? AgentError, .refused(code: "busy"))
        }
        XCTAssertEqual(shell.starts.count, starts)
        // The same run is polled and its answer shows.
        shell.polls = [Self.answer("Finished at last.")]
        let ended = try await again.turn(turn.id)
        XCTAssertEqual(ended?.status, .done)
        let lastPoll = try XCTUnwrap(shell.commands.last.flatMap(Self.script))
        XCTAssertTrue(lastPoll.contains(pending.uuidString.lowercased()))
        let texts = try await again.conversation(convs[0].id).messages.map(\.text)
        XCTAssertEqual(texts, ["Finished at last."])
        XCTAssertNil(store.channel()?.pendingRun)
    }

    func testTheMacRefusesASecondRunOnTheSameSession() async throws {
        let (client, _, shell, _) = await ready(channel(session: Self.session))
        let script = try XCTUnwrap(Self.script(of: ClaudeCodeCommand.start(folder: "/x", run: UUID(), mode: .readOnly,
                                                                            sessionID: Self.session, text: "hi")))
        XCTAssertTrue(script.contains(ClaudeCodeCommand.busy))
        XCTAssertTrue(script.contains("-lt \(ClaudeCodeCommand.runLimit)"))
        shell.startReply = ClaudeCodeCommand.busy + "\n"
        do {
            _ = try await client.send("hi", conv: 1)
            XCTFail("The Mac said busy")
        } catch {
            XCTAssertEqual(error as? AgentError, .refused(code: "busy"))
        }
    }

    func testTheChatFollowsARunningTurnWhenItComesBack() async throws {
        let store = ClaudeCodeStore(defaults: defaults)
        var saved = channel(session: Self.session)
        saved.pendingRun = UUID()
        saved.pendingStarted = Date()
        store.save(saved)
        let mac = Host(id: saved.macID, name: "Mac", hostname: "mac.example", username: "me")
        AgentConfig.save(AgentConfig(macID: mac.id, user: "me", seenNote: ClaudeCodeLines.dataNote, confirmedLeaves: true), defaults)
        let shell = FakeShell()
        shell.polls = [Self.answer("The answer that waited.")]
        let model = AgentChatModel(defaults: defaults) { _, _ in
            ClaudeCodeAdapter(shell: shell, channel: saved, store: store)
        }
        XCTAssertTrue(model.usesClaudeCode)
        await model.connect(hosts: [mac])
        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(model.messages.map(\.text), ["The answer that waited."])
        XCTAssertFalse(model.sending)
        XCTAssertEqual(model.turn?.status, .done)
        XCTAssertNil(store.channel()?.pendingRun)
    }

    func testTheAgentKindFollowsTheSavedSettings() async throws {
        let store = ClaudeCodeStore(defaults: defaults)
        let saved = channel()
        store.save(saved)
        let mac = Host(id: saved.macID, name: "Mac", hostname: "mac.example", username: "me")
        XCTAssertTrue(AgentChatModel.liveTransport(mac: mac, user: "me", defaults: defaults) is ClaudeCodeAdapter)
        XCTAssertTrue(AgentChatModel.liveTransport(mac: mac, user: "agent", defaults: defaults) is SSHAgentTransport)
        let model = AgentChatModel(defaults: defaults) { _, _ in AgentClientTests.FakeTransport() }
        // A protocol agent adopted on the same Mac replaces the Claude Code channel.
        let hello = AgentHello(protocol: AgentWire.protocolName, version: 1, name: "Home", groups: ["chat"],
                               verbs: AgentWire.chatVerbs, limits: nil,
                               data: AgentDataStatement(leavesMachine: false, note: "Stays here."))
        let config = AgentConfig(macID: mac.id, user: "me", seenNote: "Stays here.", confirmedLeaves: false)
        await model.adopt(config, client: AgentClient(transport: AgentClientTests.FakeTransport()), hello: hello)
        XCTAssertNil(store.channel())
        XCTAssertFalse(model.usesClaudeCode)
        XCTAssertTrue(AgentChatModel.liveTransport(mac: mac, user: "me", defaults: defaults) is SSHAgentTransport)
        // Claude Code adopted keeps its channel; remove forgets it.
        store.save(saved)
        await model.adopt(AgentConfig(macID: mac.id, user: "me", seenNote: ClaudeCodeLines.dataNote, confirmedLeaves: true),
                          client: AgentClient(transport: ClaudeCodeAdapter(shell: FakeShell(), channel: saved, store: store)),
                          hello: hello)
        XCTAssertNotNil(store.channel())
        XCTAssertTrue(model.usesClaudeCode)
        model.remove()
        XCTAssertNil(store.channel())
    }

    // MARK: Audit round 2

    func testThePendingRunIsSavedBeforeTheStartCommand() async throws {
        let (client, _, shell, store) = await ready()
        shell.startFailure = AgentError.offline("Kessik cannot reach the Mac.")
        do {
            _ = try await client.send("Lost reply", conv: nil)
            XCTFail("The start reply was lost")
        } catch {
            XCTAssertEqual(error as? AgentError, .offline("Kessik cannot reach the Mac."))
        }
        // The run may have started, so it stays pending and the next adapter follows it.
        let saved = try XCTUnwrap(store.channel())
        let pending = try XCTUnwrap(saved.pendingRun)
        shell.startFailure = nil
        let next = AgentClient(transport: ClaudeCodeAdapter(shell: shell, channel: saved, store: store))
        _ = try await next.check().get()
        let convs = try await next.conversations()
        let conv = try XCTUnwrap(convs.first)
        let page = try await next.conversation(conv.id)
        let turn = try XCTUnwrap(page.turn)
        XCTAssertEqual(turn.status, .running)
        shell.polls = ["__KESSIK_CC_GONE__\n"]
        do {
            _ = try await next.turn(turn.id)
            XCTFail("The run never started, so it is gone")
        } catch {
            XCTAssertEqual(error as? AgentError, .offline(ClaudeCodeLines.lost))
        }
        let lastPoll = try XCTUnwrap(shell.commands.last.flatMap(Self.script))
        XCTAssertTrue(lastPoll.contains(pending.uuidString.lowercased()))
        XCTAssertNil(store.channel()?.pendingRun)

        // A Mac that answers and starts nothing leaves no pending run.
        shell.startReply = ClaudeCodeCommand.noFolder + "\n"
        do {
            _ = try await next.send("Again", conv: nil)
            XCTFail("No folder")
        } catch {
            XCTAssertEqual(error as? AgentError, .offline(ClaudeCodeLines.noFolder))
        }
        XCTAssertNil(store.channel()?.pendingRun)
    }

    func testCommandsOfTheSecondAudit() throws {
        for mode in ClaudeCodeMode.allCases {
            XCTAssertTrue(ClaudeCodeCommand.arguments(mode: mode, sessionID: nil).contains("--disable-slash-commands"))
        }
        let start = try XCTUnwrap(Self.script(of: ClaudeCodeCommand.start(folder: "/x", run: UUID(), mode: .readOnly,
                                                                           sessionID: nil, text: "hi")))
        let poll = try XCTUnwrap(Self.script(of: ClaudeCodeCommand.poll(run: UUID())))
        // base64 -d, and -D where -d is not known.
        XCTAssertTrue(start.contains("base64 -d 2>/dev/null || printf"))
        XCTAssertTrue(start.contains("base64 -D"))
        XCTAssertEqual(Self.message(of: start), "hi")
        // No shared temporary folder: without the user's own one, nothing starts and the poll finds nothing.
        for script in [start, poll] { XCTAssertFalse(script.contains("/tmp")) }
        XCTAssertTrue(start.contains(ClaudeCodeCommand.noTemp))
        XCTAssertTrue(poll.contains(#"[ -n "$base" ] || { echo "# + ClaudeCodeCommand.gone + "; exit 0; }"))
        // The watchdog ends with the run, and stops only a process that is still Claude Code.
        let child = ClaudeCodeCommand.child
        XCTAssertTrue(child.contains(#"kill "$w""#))
        XCTAssertTrue(child.contains(#"ps -p "$p" -o command="#))
        XCTAssertTrue(child.contains("sleep 5"))
        XCTAssertFalse(child.contains("sleep \(ClaudeCodeCommand.runLimit)"))
        XCTAssertTrue(ClaudeCodeMode.edits.detail.contains("scripts that run later"))
    }

    func testAClaudeCodeTurnIsFollowedForItsWholeRunLimit() {
        let store = ClaudeCodeStore(defaults: defaults)
        let saved = channel()
        store.save(saved)
        AgentConfig.save(AgentConfig(macID: saved.macID, user: "me", seenNote: ClaudeCodeLines.dataNote, confirmedLeaves: true), defaults)
        let model = AgentChatModel(defaults: defaults) { _, _ in FakeShell() }
        XCTAssertGreaterThanOrEqual(Double(model.followPolls) * 1.5, Double(ClaudeCodeCommand.runLimit))
        store.remove()
        XCTAssertEqual(model.followPolls, 400)
    }
}
