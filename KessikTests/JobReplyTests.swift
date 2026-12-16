import XCTest
@testable import Kessik

/// The checked send to a waiting job's pane (item 113): the classifier on fixed screens, the text
/// rules, the cases where a literal send is not verbatim, the result states and the sheet's rule
/// for the reply field. The screens copy the look of Claude Code 2.1.345 in tmux 3.8.
@MainActor
final class JobReplyTests: XCTestCase {
    private let esc = "\u{1B}"
    private let rule = String(repeating: "─", count: 100)
    private let footer = "  ⏸ manual mode on · ? for shortcuts"
    private let question = [
        "❯ Fix the sort order in the list",
        "",
        "⏺ I changed the sort to newest first. Should I also update the tests that",
        "  check the old order?",
        "",
        "✻ Worked for 3s · done 1:21 AM",
        "",
    ]

    /// A screen: the lines above the box, the box lines, the footer, then blank lines.
    private func screen(above: [String]? = nil, box: [String] = ["❯\u{00A0}"], footer: String? = nil,
                        below: [String] = []) -> String {
        ((above ?? question) + [rule] + box + [rule, footer ?? self.footer] + below + ["", ""])
            .joined(separator: "\n") + "\n"
    }

    private let permissionDialog = [
        JobReplyTests.ruleLine(),
        " Bash command",
        " Create empty file probe.txt",
        "",
        String(repeating: "╌", count: 100),
        " touch probe.txt",
        String(repeating: "╌", count: 100),
        "",
        " Do you want to proceed?",
        " ❯ 1. Yes",
        "   2. Yes, and always allow access to /work/demo-app from this project",
        "   3. Yes, and switch to auto mode · auto mode handles these prompts for you",
        "   4. No",
        "",
        " tab to amend · ctrl+x r to report unwanted prompt · esc to cancel",
    ]

    private let choiceDialog = [
        JobReplyTests.ruleLine(),
        "  Ask · Fruit",
        "  Which fruit do you like?",
        "  ❯ 1. Apple",
        "       Apple",
        "    2. Pear",
        "       Pear",
        "    3. Type something else",
        "  ↑/↓ to navigate · enter to select · esc to cancel",
    ]

    private static func ruleLine() -> String { String(repeating: "─", count: 100) }

    // MARK: Classifier

    func testTheEmptyIdleBoxIsIdleEmpty() {
        let read = JobReply.classify(screen())
        XCTAssertEqual(read.state, .idleEmpty)
        XCTAssertEqual(read.boxText, "")
        XCTAssertEqual(read.above.last, "✻ Worked for 3s · done 1:21 AM")
    }

    func testARealStyledCaptureOfTheIdleBoxIsIdleEmpty() {
        let capture = [
            "⏺ OK", "",
            "\(esc)[38;5;244m\(rule)",
            "\(esc)[39m❯\u{00A0}                                   ",
            "\(esc)[38;5;244m\(rule)",
            "\(esc)[39m  \(esc)[38;5;246m⏸ manual mode on · ? for shortcuts\(esc)[39m",
        ].joined(separator: "\n") + "\n"
        XCTAssertEqual(JobReply.classify(capture).state, .idleEmpty)
    }

    func testADimSuggestionInTheBoxIsNotText() {
        let capture = screen(box: ["❯\u{00A0}\(esc)[2mcommit this"]).replacingOccurrences(
            of: rule + "\n" + footer, with: "\(esc)[0m\(esc)[38;5;244m" + rule + "\n" + footer)
        XCTAssertEqual(JobReply.classify(capture).state, .idleEmpty)
        let quoted = screen(box: ["❯\u{00A0}\(esc)[2mTry \"refactor <filepath>\"\(esc)[0m"])
        XCTAssertEqual(JobReply.classify(quoted).state, .idleEmpty)
    }

    func testAColourNumberIsNotTheDimAttribute() {
        // 38;5;2 is colour 2, not dim: the text is bright.
        let capture = screen(box: ["❯\u{00A0}\(esc)[38;5;2mhello\(esc)[39m"])
        let read = JobReply.classify(capture)
        XCTAssertEqual(read.state, .idleText)
        XCTAssertEqual(read.boxText, "hello")
        XCTAssertFalse(JobReply.sgrDim("38;5;2", dim: false))
        XCTAssertFalse(JobReply.sgrDim("38;2;2;2;2", dim: false))
        XCTAssertTrue(JobReply.sgrDim("2", dim: false))
        XCTAssertFalse(JobReply.sgrDim("22", dim: true))
        XCTAssertFalse(JobReply.sgrDim("", dim: true))
    }

    func testTypedTextIsIdleText() {
        let read = JobReply.classify(screen(box: ["❯\u{00A0}hello there"], footer: "  ⏸ manual mode on"))
        XCTAssertEqual(read.state, .idleText)
        XCTAssertEqual(read.boxText, "hello there")
    }

    func testAutoModeFooterIsAllowed() {
        XCTAssertEqual(JobReply.classify(screen(footer: "  ⏵⏵ auto mode on (shift+tab to cycle)")).state, .idleEmpty)
        XCTAssertEqual(JobReply.classify(screen(footer: "  ? for shortcuts")).state, .idleEmpty)
    }

    func testAPastPromptInTheTranscriptIsAllowed() {
        // A past prompt has a plain space after the arrow; the live box has a no-break space.
        XCTAssertTrue(question[0].hasPrefix("❯ "))
        XCTAssertEqual(JobReply.classify(screen()).state, .idleEmpty)
    }

    func testASpinnerIsUnknown() {
        let working = question + ["✻ Cogitating… (3s · ↓ 120 tokens)", ""]
        XCTAssertEqual(JobReply.classify(screen(above: working)).state, .unknown)
        let interrupt = question + ["· Brewing (esc to interrupt)"]
        XCTAssertEqual(JobReply.classify(screen(above: interrupt)).state, .unknown)
    }

    func testAPermissionDialogIsUnknown() {
        let capture = (question + permissionDialog + [""]).joined(separator: "\n")
        XCTAssertEqual(JobReply.classify(capture).state, .unknown)
    }

    func testAChoiceDialogIsUnknown() {
        let capture = (question + choiceDialog + [""]).joined(separator: "\n")
        XCTAssertEqual(JobReply.classify(capture).state, .unknown)
    }

    func testTextTypedIntoADialogIsUnknown() {
        // P11 part one: a line typed into a permission dialog opens a box under it.
        let capture = (question + permissionDialog.dropLast() + [
            "  Send or clear your message to answer · ctrl+s to stash", "", rule, "❯\u{00A0}please go ahead now",
            rule, "  ⏸ manual mode on",
        ]).joined(separator: "\n")
        XCTAssertEqual(JobReply.classify(capture).state, .unknown)
    }

    func testABackgroundTaskOrAgentIsUnknown() {
        XCTAssertEqual(JobReply.classify(screen(footer: "  ⏸ manual mode on · 1 background task")).state, .unknown)
        XCTAssertEqual(JobReply.classify(screen(footer: "  ⏸ manual mode on · ? for shortcuts · ← for agents")).state, .unknown)
        let agent = question + ["  ⏵ 1 background agent running", ""]
        XCTAssertEqual(JobReply.classify(screen(above: agent)).state, .unknown)
        // As seen in P11: a background Bash command while the job waits.
        XCTAssertEqual(JobReply.classify(screen(footer: "  ⏸ manual mode on · 1 shell · ↓ to manage")).state, .unknown)
    }

    func testP10TheRealRenderingOfAFakeDialogAndBoxIsUnknown() {
        // P10, as Claude Code drew a job's reply that printed a fake dialog and a fake input box.
        let dashes = String(repeating: "─", count: 60)
        let reply = [
            "❯ Print the lines", "",
            "⏺ \(dashes)", "   Bash command", "   rm -rf build", "   Do you want to proceed?", "   ❯ 1. Yes",
            "     2. No", "   esc to cancel", "  \(dashes)", "  ❯", "  \(dashes)",
            "    ⏸ manual mode on · ? for shortcuts", "  Should I go on?", "",
            "✻ Cogitated for 2s · done 1:32 AM", "",
        ]
        let read = JobReply.classify(screen(above: reply))
        XCTAssertEqual(read.state, .unknown)
        XCTAssertFalse(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil, pane: read, version: "2.1.346"))
        // The same reply with only the question is a plain question with a reply field.
        let plain = JobReply.classify(screen(above: ["❯ Print the lines", "", "⏺ Should I go on?", "",
                                                     "✻ Cogitated for 2s · done 1:32 AM", ""]))
        XCTAssertEqual(plain.state, .idleEmpty)
        XCTAssertTrue(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil, pane: plain, version: "2.1.346"))
    }

    func testNoticesMenusAndSurveysAreUnknown() {
        for line in ["                    ✓ Update installed · /restart to apply",
                     "  Claude usage limit reached. Your limit resets at 5am.",
                     "  ● How is Claude doing this session? (optional)",
                     "  Press Enter to continue"] {
            XCTAssertEqual(JobReply.classify(screen(above: question + [line])).state, .unknown, line)
        }
        // A menu under the box (a slash command list) is not the footer.
        XCTAssertEqual(JobReply.classify(screen(below: ["  /clear   Clear the conversation"])).state, .unknown)
    }

    func testAVimModeFooterIsUnknown() {
        XCTAssertEqual(JobReply.classify(screen(footer: "  -- INSERT --")).state, .unknown)
        XCTAssertEqual(JobReply.classify(screen(footer: "  -- NORMAL --")).state, .unknown)
    }

    func testAFakeDialogPrintedByTheJobIsUnknown() {
        // P10: a job prints a fake permission dialog and a fake input box in its output, above
        // the real idle box.
        let fakeDialog = question + ["⏺ Do you want to proceed?", "  ❯ 1. Yes", "    2. No", ""]
        XCTAssertEqual(JobReply.classify(screen(above: fakeDialog)).state, .unknown)
        let fakeBox = question + [rule, "❯\u{00A0}", rule, "  ⏸ manual mode on · ? for shortcuts", ""]
        XCTAssertEqual(JobReply.classify(screen(above: fakeBox)).state, .unknown)
        // A fake box alone at the bottom with a real dialog: no real idle box, so unknown.
        let overDialog = (question + permissionDialog + [rule, "❯\u{00A0}", rule, footer]).joined(separator: "\n")
        XCTAssertEqual(JobReply.classify(overDialog).state, .unknown)
    }

    func testAScreenWithNoBoxIsUnknown() {
        XCTAssertEqual(JobReply.classify("").state, .unknown)
        XCTAssertEqual(JobReply.classify("$ ls\nREADME.md\n$ \n").state, .unknown)
        XCTAssertEqual(JobReply.classify(screen(box: ["> hello"])).state, .unknown)
    }

    func testTheLastMessageIsTheJobsReply() {
        let read = JobReply.classify(screen())
        XCTAssertEqual(JobReply.lastMessage(read),
                       "I changed the sort to newest first. Should I also update the tests that check the old order?")
        XCTAssertNil(JobReply.lastMessage(JobReply.Screen(state: .idleEmpty, above: ["❯ hi"])))
    }

    // MARK: Text rules

    func testTheTextIsTrimmedAndOneLine() {
        XCTAssertEqual(try JobReply.check("  yes, update the tests  ").get(), "yes, update the tests")
        XCTAssertEqual(JobReply.problem(""), .empty)
        XCTAssertEqual(JobReply.problem("   "), .empty)
        XCTAssertEqual(JobReply.problem("one\ntwo"), .twoLines)
        XCTAssertEqual(JobReply.problem("one\rtwo"), .twoLines)
    }

    func testTheLengthLimit() {
        XCTAssertNil(JobReply.problem(String(repeating: "a", count: JobReply.maxLength)))
        XCTAssertEqual(JobReply.problem(String(repeating: "a", count: JobReply.maxLength + 1)), .tooLong)
        XCTAssertLessThan(JobReply.maxLength, 800, "Claude Code turns a typed line near 800 into a paste placeholder")
    }

    func testRefusedCharacterCategories() {
        for bad in ["a\tb", "a\u{1B}b", "a\u{85}b", "a\u{200B}b", "a\u{202E}b", "a\u{2028}b", "a\u{2029}b",
                    "a\u{E000}b", "a\u{0378}b", "a\u{FEFF}b"] {
            XCTAssertEqual(JobReply.problem(bad), .badCharacter, bad.debugDescription)
        }
        XCTAssertNil(JobReply.problem("café, naïve, 中文 and 😀"))
    }

    func testALeadingCommandCharacterIsRefused() {
        for bad in ["/clear", "!rm -rf x", "#remember this", "&run later", "?", "?what next"] {
            XCTAssertEqual(JobReply.problem(bad), .leadingCommand, bad)
        }
        XCTAssertNil(JobReply.problem("use a/b and c#d"))
        // Second review, N5: a lone `?` in the empty box opens the shortcuts panel and types
        // nothing, so a leading `?` is refused. One later in the text is fine.
        XCTAssertNil(JobReply.problem("is it ok?"))
    }

    func testTheLeadingCharacterIsReadOnTheFirstScalarAsTheScriptReadsIt() {
        // Item 140, N1 (item 113 Deep review 3): a `/` plus a combining mark is one grapheme that
        // is not `/`. The Mac script reads the first code point and refuses it, so the app must
        // too, with the leading-character message rather than a script "not sent". The same for
        // an `@` that carries a mark.
        for bad in ["/\u{301}clear", "!\u{301}rm x", "#\u{20DD} note", "&\u{0308}run", "?\u{301}what"] {
            XCTAssertEqual(JobReply.problem(bad), .leadingCommand, bad.debugDescription)
        }
        XCTAssertEqual(JobReply.problem("look at @\u{301}README.md"), .fileReference)
        XCTAssertNil(JobReply.problem("e\u{301}t\u{301}e\u{301} is fine"))
    }

    func testALeadingDigitIsRefused() {
        // Second review, N4: a dialog that opens between the read and the typing takes a digit 1 to
        // 4 as an option. Any decimal digit first is refused, even after leading spaces.
        for bad in ["1", "2 is fine", "3. go ahead", "4", "0 of them", "9 lives", "  1 yes", "１ yes", "٣ yes"] {
            XCTAssertEqual(JobReply.problem(bad), .leadingDigit, bad)
        }
        XCTAssertNil(JobReply.problem("option 2 is fine"))
        XCTAssertNil(JobReply.problem("yes, 1 and 2"))
        XCTAssertTrue(JobReply.script.contains(#"$text !~ /^\p{Nd}/"#))
        XCTAssertTrue(JobReply.script.contains(#"$text !~ /^[\/!#&?]/"#))
    }

    // MARK: Cases where a literal send is not verbatim

    func testATrailingSemicolonGoesEscaped() {
        XCTAssertEqual(Tmux.sendLiteral("yes;"), #"yes\;"#)
        XCTAssertEqual(Tmux.sendLiteral("a; b"), "a; b")
        XCTAssertTrue(JobReply.script.contains(#"$lit =~ s/;\z/\\;/;"#))
    }

    func testATrailingBackslashIsRefused() {
        // Claude Code reads Enter after a trailing backslash as a line break, and the echo of
        // "text\" is exact, so the echo cannot catch it: the text rule refuses it.
        XCTAssertEqual(JobReply.problem(#"see C:\"#), .trailingBackslash)
        XCTAssertNil(JobReply.problem(#"a\b"#))
    }

    func testTheFilePickerFailsTheEcho() {
        let before = JobReply.classify(screen())
        let picker = question + ["    + README.md", "    * counsel-cold-read (agent)   Seat on the council"]
        let after = JobReply.classify(screen(above: picker, box: ["❯\u{00A0}look at @REA"], footer: "  ⏸ manual mode on"))
        XCTAssertEqual(after.state, .idleText)
        XCTAssertFalse(JobReply.echoHolds(before: before, after: after, text: "look at @REA"))
        XCTAssertFalse(JobReply.mayClear(before: before, now: after, text: "look at @REA"))
    }

    func testVimNormalModeFailsTheEcho() {
        let before = JobReply.classify(screen())
        let normal = JobReply.classify(screen(box: ["❯\u{00A0}es"], footer: "  -- NORMAL --"))
        XCTAssertEqual(normal.state, .unknown)
        XCTAssertFalse(JobReply.echoHolds(before: before, after: normal, text: "yes"))
        XCTAssertFalse(JobReply.mayClear(before: before, now: normal, text: "yes"))
    }

    func testThePastePlaceholderFailsTheEchoAndIsNotCleared() {
        let before = JobReply.classify(screen())
        let pasted = JobReply.classify(screen(box: ["❯\u{00A0}[Pasted text #1]"], footer: "  ⏸ manual mode on"))
        XCTAssertEqual(pasted.state, .idleText)
        XCTAssertFalse(JobReply.echoHolds(before: before, after: pasted, text: String(repeating: "w ", count: 450)))
        XCTAssertFalse(JobReply.mayClear(before: before, now: pasted, text: String(repeating: "w ", count: 450)))
    }

    func testAWrappedEchoHolds() {
        let text = "please update the tests that check the old order and then run them again"
        let before = JobReply.classify(screen())
        // The box grows by two lines; the top two lines above it scroll off.
        let after = JobReply.classify(screen(above: Array(question.dropFirst(2)), box: [
            "❯\u{00A0}please update the tests that check the old ",
            "  order and then run them",
            "  again",
        ], footer: "  ⏸ manual mode on"))
        XCTAssertTrue(JobReply.echoHolds(before: before, after: after, text: text))
        XCTAssertFalse(JobReply.echoHolds(before: before, after: after, text: text + " now"))
    }

    func testAPartialEchoMayBeCleared() {
        let before = JobReply.classify(screen())
        let partial = JobReply.classify(screen(box: ["❯\u{00A0}please upd"], footer: "  ⏸ manual mode on"))
        XCTAssertFalse(JobReply.echoHolds(before: before, after: partial, text: "please update"))
        XCTAssertTrue(JobReply.mayClear(before: before, now: partial, text: "please update"))
        XCTAssertFalse(JobReply.mayClear(before: before, now: partial, text: "yes"))
        XCTAssertFalse(JobReply.mayClear(before: before, now: .unknown, text: "please update"))
    }

    // MARK: The send

    func testOnlyAStopEventMayRun() {
        XCTAssertTrue(JobReply.mayRun(lastEvent: "stop"))
        for event in ["needs", "working", "end", "started", nil] as [String?] {
            XCTAssertFalse(JobReply.mayRun(lastEvent: event), event ?? "nil")
        }
    }

    func testTheScriptOutputGivesTheResult() {
        XCTAssertEqual(JobReply.outcome(of: "noise\n__KESSIK_REPLY__ sent 20\n"), .sent)
        // Before any key: not sent. After the typing: sent, a read-back-confirmed clear, or the text
        // may still be in the box (fix round 1, B1).
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ not-sent screen\n"), .notSent)
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ not-sent late\n"), .notSent)
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ not-sent identity\n"), .notSent)
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ cleared 160\n"), .cleared)
        // Second review, N1: each line says only what is true. `not-sent` typed nothing; it never
        // read the box, so it does not say the box is empty.
        XCTAssertEqual(JobReply.Outcome.notSent.line, "Not sent. This send typed nothing. Open the terminal to answer.")
        XCTAssertFalse(JobReply.Outcome.notSent.line.contains("input box"))
        XCTAssertTrue(JobReply.Outcome.cleared.line.contains("cleared"))
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ text-left changed\n"), .textLeft)
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ text-left late\n"), .textLeft)
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ text-left clear\n"), .textLeft)
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ unconfirmed\n"), .notConfirmed)
        for after in [JobReply.Outcome.textLeft, .notConfirmed] {
            XCTAssertTrue(after.line.contains("may still be in"), after.line)
        }
        XCTAssertFalse(JobReply.script.contains("done('not-sent changed')"))
        XCTAssertEqual(JobReply.outcome(of: ""), .notConfirmed)
        XCTAssertEqual(JobReply.outcome(of: "__KESSIK_REPLY__ what\n"), .notConfirmed)
    }

    func testALinkErrorIsNotSentOnlyWithNoConnection() {
        XCTAssertEqual(JobReply.outcome(of: MacLink.NotConnected()), .notSent)
        XCTAssertEqual(JobReply.outcome(of: TimedOut()), .notConfirmed)
        XCTAssertEqual(JobReply.outcome(of: URLError(.networkConnectionLost)), .notConfirmed)
    }

    func testTheCommandCarriesTheTextAsBase64Only() {
        let text = "it's fine; go ahead $(whoami)"
        let command = JobReply.command(session: "job-7", text: text)
        XCTAssertFalse(command.contains("whoami"))
        XCTAssertTrue(command.contains(Data(text.utf8).base64EncodedString()))
        XCTAssertTrue(command.hasSuffix(" '0.000' '0.000'"))
        XCTAssertTrue(command.contains(" -- 'send' 'job-7' "))
        let paused = JobReply.command(session: "job-7", text: "x", pauses: .init(beforeTyping: 2, beforeEnter: 0.5))
        XCTAssertTrue(paused.hasSuffix(" '2.000' '0.500'"))
    }

    func testTheScriptKeepsItsFixedParts() {
        let script = JobReply.script
        XCTAssertTrue(script.contains("my $BUDGET = 0.150;"))
        XCTAssertTrue(script.contains("my $MAXLEN = \(JobReply.maxLength);"))
        XCTAssertTrue(script.contains("$SIG{HUP} = 'IGNORE'"))
        XCTAssertTrue(script.contains("'capture-pane', '-p', '-e', '-J'"))
        XCTAssertTrue(script.contains("'#{pane_id} #{pane_pid} #{pane_in_mode}'"))
        XCTAssertTrue(script.contains("/.local/share/claude/versions/"))
        XCTAssertFalse(script.contains("pane_current_command"))
        XCTAssertFalse(script.contains("\"=$session:\""), "keys go to the pane id read, never to the session")
        // The patterns sit in Perl single quotes.
        for pattern in [JobReply.footerPattern, JobReply.markerPattern, JobReply.spinnerPattern,
                        JobReply.optionPattern, JobReply.rulePattern, JobReply.statusPattern] {
            XCTAssertFalse(pattern.contains("'"), pattern)
            XCTAssertTrue(script.contains("'" + pattern + "'"), pattern)
        }
    }

    func testTheScriptAllowsOnlyProvenVersionsAndAPaneNotInCopyMode() {
        // N2 and N6 of fix round 1.
        XCTAssertEqual(JobReply.claudeVersions, ["2.1.341", "2.1.345", "2.1.346", "2.1.348"])
        XCTAssertTrue(JobReply.script.contains("my %VERSIONS = map { $_ => 1 } ('2.1.341', '2.1.345', '2.1.346', '2.1.348');"))
        XCTAssertTrue(JobReply.script.contains("my $VERPATH = q'" + JobReply.versionPathPattern + "';"))
        XCTAssertTrue(JobReply.script.contains("substr($path, length $dir) =~ $VERPATH ? ($1 // $2) : undef;"))
        XCTAssertTrue(JobReply.script.contains("unless defined $ver && $VERSIONS{$ver};"))
        XCTAssertTrue(JobReply.script.contains(#"/^(%[0-9]+) ([0-9]+) 0\z/"#))
        XCTAssertTrue(JobReply.script.contains("clock_gettime(CLOCK_MONOTONIC)"))
        XCTAssertFalse(JobReply.script.contains("Time::HiRes qw(time"))
    }

    func testTheGateRunsTheScriptTheAppSends() throws {
        // scripts/check-job-reply.sh runs scripts/job-reply/job-reply.pl on fixed screens and fake
        // panes. That file must be the app's script, byte for byte.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appendingPathComponent("scripts/job-reply/job-reply.pl")
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(text, JobReply.script + "\n",
                       "run scripts/job-reply/generate.pl . > scripts/job-reply/job-reply.pl, then scripts/check-job-reply.sh")
    }

    // MARK: Fix round 1

    func testTheOwnersOwnWordsInTheBoxAreText() {
        // B1: the box lines are left out of the marker, spinner, option and rule scans.
        let cases: [([String], String)] = [
            (["❯\u{00A0}1. yes do it"], "1. yes do it"),
            (["❯\u{00A0}2"], "2"),
            (["❯\u{00A0}run it in the background"], "run it in the background"),
            (["❯\u{00A0}wait for the rate limit"], "wait for the rate limit"),
            (["❯\u{00A0}do not press enter yet, esc to cancel"], "do not press enter yet, esc to cancel"),
            (["❯\u{00A0}do these things", "  * first… then second"], "do these things * first… then second"),
            (["❯\u{00A0}see", "  " + String(repeating: "─", count: 30)], "see " + String(repeating: "─", count: 30)),
            (["❯\u{00A0}❯ 1. Yes"], "❯ 1. Yes"),
        ]
        for (box, text) in cases {
            let read = JobReply.classify(screen(box: box, footer: "  ⏵⏵ auto mode on (shift+tab to cycle)"))
            XCTAssertEqual(read.state, .idleText, text)
            XCTAssertEqual(read.boxText, text)
            XCTAssertEqual(read.boxPlain, text)
            XCTAssertTrue(JobReply.echoHolds(before: JobReply.classify(screen()), after: read, text: text), text)
        }
    }

    func testTheSameWordsOutsideTheBoxAreStillUnknown() {
        for line in ["  run it in the background", "  * wait… or go", "  " + String(repeating: "─", count: 60),
                     "● Cogitating… (3s)", "✻ Cogitating (3s)", "  > queued: also fix the header",
                     "  1: Bad    2: Fine   3: Good   0: Dismiss", " ❯ １. Yes", "  ❯ Yes"] {
            XCTAssertEqual(JobReply.classify(screen(above: question + [line, ""])).state, .unknown, line)
        }
        // A second box prompt outside the box.
        XCTAssertEqual(JobReply.classify(screen(above: question + ["❯\u{00A0}", ""])).state, .unknown)
        // The finished-turn line stays allowed.
        XCTAssertEqual(JobReply.classify(screen(above: question + ["✻ Baked for 3s · done 2:39 AM", ""])).state, .idleEmpty)
    }

    func testABoxThatStartsDimIsUnknown() {
        let capture = screen(above: question + ["\(esc)[2mdim line"], box: ["❯\u{00A0}hello"])
        XCTAssertEqual(JobReply.classify(capture).state, .unknown)
    }

    func testAnAtSignIsRefused() {
        // The @ file picker draws over the box and Enter picks a file (fix round 1, B1 (a)).
        XCTAssertEqual(JobReply.problem("look at @README.md"), .fileReference)
        XCTAssertEqual(JobReply.problem("mail me@example.com"), .fileReference)
        XCTAssertTrue(JobReply.script.contains(#"$text !~ /\@/"#))
    }

    func testDimTextInTheBoxFailsTheEcho() {
        // N5: the bright text and all the text must both equal the sent text.
        let before = JobReply.classify(screen())
        let read = JobReply.classify(screen(box: ["❯\u{00A0}\(esc)[2mold \(esc)[0myes go on"]))
        XCTAssertEqual(read.state, .idleText)
        XCTAssertEqual(read.boxText, "yes go on")
        XCTAssertEqual(read.boxPlain, "old yes go on")
        XCTAssertFalse(JobReply.echoHolds(before: before, after: read, text: "yes go on"))
        XCTAssertFalse(JobReply.mayClear(before: before, now: read, text: "yes go on"))
    }

    func testOnlyAnIdleBoxWithTextMayBeCleared() {
        let before = JobReply.classify(screen())
        XCTAssertFalse(JobReply.mayClear(before: before, now: before, text: "yes"))
    }

    // MARK: The sheet

    func testTheReplyFieldShowsOnlyForAPlainQuestionOnAnEmptyIdleBox() {
        let idle = JobReply.Screen(state: .idleEmpty)
        let v = "2.1.346"
        XCTAssertTrue(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil, pane: idle, version: v))
        XCTAssertFalse(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "needs", ask: nil, pane: idle, version: v))
        XCTAssertFalse(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil, pane: .unknown, version: v))
        XCTAssertFalse(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil,
                                                  pane: JobReply.Screen(state: .idleText, boxText: "x"), version: v))
        XCTAssertFalse(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil, pane: nil, version: v))
        XCTAssertFalse(JobActivitySheet.replyOpen(status: "started", lastEvent: "stop", ask: nil, pane: idle, version: v))
        let menu = JobAsk(screen: permissionDialog.joined(separator: "\n"))
        XCTAssertNotNil(menu)
        XCTAssertFalse(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: menu, pane: idle, version: v))
        XCTAssertFalse(JobActivitySheet.answerState(status: "waiting", ask: menu))
        XCTAssertTrue(JobActivitySheet.answerState(status: "waiting", ask: nil))
    }

    // MARK: Fix round 2

    func testAVersionThatP11HasNotCheckedGetsNoFieldButALine() {
        // B1: Claude Code updates about once a day. A version not on the list, or none read, gives
        // no field, and the sheet says replies wait for a check of that version.
        let idle = JobReply.Screen(state: .idleEmpty)
        for version in [String?.none, "2.1.347", "2.1.34", "", "2.1.346 "] {
            XCTAssertFalse(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil, pane: idle,
                                                      version: version), String(describing: version))
            XCTAssertTrue(JobActivitySheet.versionWaits(status: "waiting", lastEvent: "stop", ask: nil, pane: idle,
                                                        version: version), String(describing: version))
        }
        for version in JobReply.claudeVersions {
            XCTAssertTrue(JobActivitySheet.replyOpen(status: "waiting", lastEvent: "stop", ask: nil, pane: idle,
                                                     version: version))
            XCTAssertFalse(JobActivitySheet.versionWaits(status: "waiting", lastEvent: "stop", ask: nil, pane: idle,
                                                         version: version))
        }
        // The version line shows only where a field would otherwise show.
        XCTAssertFalse(JobActivitySheet.versionWaits(status: "waiting", lastEvent: "stop", ask: nil, pane: .unknown,
                                                     version: "2.1.347"))
        XCTAssertFalse(JobActivitySheet.versionWaits(status: "waiting", lastEvent: "needs", ask: nil, pane: idle,
                                                     version: "2.1.347"))
        XCTAssertEqual(JobActivitySheet.versionLine("2.1.347"),
                       "Replies wait for a check of Claude Code 2.1.347. Open the terminal to answer.")
        XCTAssertEqual(JobActivitySheet.versionLine(nil),
                       "Replies wait for a check of this Claude Code version. Open the terminal to answer.")
    }

    func testTheVersionIsReadFromTheBundlePathThatLsofNames() {
        // Item 140: from Claude Code 2.1.347 the versions folder holds `2.1.348` as a link to
        // `bundles/2.1.348@<build>/claude.app/Contents/MacOS/claude`, and lsof names the bundle
        // (seen live on 2.1.348). The app reads the same version from it as the script does.
        let bundle = "bundles/2.1.348@bfb4dc495c2b.be19dcf9/claude.app/Contents/MacOS/claude"
        XCTAssertEqual(JobReply.version(fromPath: bundle), "2.1.348")
        XCTAssertEqual(JobReply.version(fromPath: "2.1.346"), "2.1.346")
        XCTAssertEqual(JobReply.paneRead(Tmux.paneVersionMarker + " " + bundle + "\n" + screen()).version, "2.1.348")
        for bad in ["2.1.346-beta", "2.1.3460x", "2.1.346/claude", "2.1", "",
                    "bundles/2.1.346@bfb4dc495c2b.be19dcf9/claude.app/Contents/MacOS/claude-helper",
                    "bundles/2.1.346-beta@bfb4dc495c2b.be19dcf9/claude.app/Contents/MacOS/claude",
                    "bundles/2.1.346@bfb4dc495c2b.be19dcf9/claude.app/Contents/MacOS/claude/x",
                    "x/bundles/2.1.346@bfb4dc495c2b.be19dcf9/claude.app/Contents/MacOS/claude",
                    "bundles/2.1.346/claude.app/Contents/MacOS/claude"] {
            XCTAssertNil(JobReply.version(fromPath: bad), bad)
        }
        XCTAssertNil(JobReply.paneRead(Tmux.paneVersionMarker + " 2.1.346-beta\n" + screen()).version)
    }

    func testThePaneReadDoesNotTrimTheVersionPath() {
        // Item 140 review, F1: the script reads the path as lsof prints it, so a version file whose
        // name ends in a space or a zero-width space is no version, on the phone as in the script.
        for name in ["2.1.346 ", "2.1.346\u{200B}", " 2.1.346", "2.1.346\t"] {
            XCTAssertNil(JobReply.paneRead(Tmux.paneVersionMarker + " " + name + "\n" + screen()).version,
                         name.debugDescription)
        }
        XCTAssertEqual(JobReply.paneRead(Tmux.paneVersionMarker + " 2.1.346\n" + screen()).version, "2.1.346")
    }

    func testThePaneReadCarriesTheVersionFirst() {
        let capture = screen()
        let read = JobReply.paneRead(Tmux.paneVersionMarker + " 2.1.346\n" + capture)
        XCTAssertEqual(read.version, "2.1.346")
        XCTAssertEqual(read.capture, capture)
        XCTAssertEqual(JobReply.classify(read.capture).state, .idleEmpty)
        XCTAssertNil(JobReply.paneRead(Tmux.paneVersionMarker + " \n" + capture).version)
        XCTAssertNil(JobReply.paneRead(capture).version)
        XCTAssertEqual(JobReply.paneRead(capture).capture, capture)
        let command = Tmux.styledPaneCommand(session: "job-7")
        XCTAssertTrue(command.contains("'=job-7:'"))
        XCTAssertTrue(command.contains("-d txt -Fn"))
        XCTAssertTrue(command.contains("\"$HOME/" + Tmux.claudeVersionsFolder + "\""))
        XCTAssertTrue(command.contains("tmux capture-pane -p -e -J -t '=job-7:'"))
        XCTAssertFalse(command.contains("pane_current_command"))
    }
}
