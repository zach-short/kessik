import XCTest
@testable import Kessik

/// The reader's reading of a Claude Code transcript, of the Mac's reply and of Claude's markdown.
/// The lines have the shape Claude Code 2.1 writes, with synthetic text.
final class ReaderTranscriptTests: XCTestCase {
    private let prompt = #"{"parentUuid":null,"isSidechain":false,"promptId":"p1","type":"user","message":{"role":"user","content":"Add a README."},"uuid":"u1"}"#
    private let thinking = #"{"parentUuid":"u1","isSidechain":false,"message":{"role":"assistant","content":[{"type":"thinking","thinking":"hidden"}]},"type":"assistant","uuid":"a1"}"#
    private let toolUse = #"{"parentUuid":"a1","isSidechain":false,"message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_1","name":"Bash","input":{"command":"ls -la","description":"List the files"}}]},"type":"assistant","uuid":"a2"}"#
    private let toolResult = #"{"parentUuid":"a2","isSidechain":false,"promptId":"p1","type":"user","message":{"role":"user","content":[{"tool_use_id":"toolu_1","type":"tool_result","content":"README.md","is_error":false}]},"uuid":"u2"}"#
    private let reply = #"{"parentUuid":"u2","isSidechain":false,"message":{"role":"assistant","content":[{"type":"text","text":"I added `README.md`.\n"}]},"type":"assistant","uuid":"a3"}"#

    private func transcript(_ lines: String...) -> ReaderTranscript {
        var transcript = ReaderTranscript()
        transcript.append(lines: lines.joined(separator: "\n"))
        return transcript
    }

    func testATurnBecomesAPromptAToolAndAReply() {
        let blocks = transcript(prompt, thinking, toolUse, toolResult, reply).blocks
        XCTAssertEqual(blocks.map(\.kind), [.prompt, .tool, .reply])
        XCTAssertEqual(blocks[0].text, "Add a README.")
        XCTAssertEqual(blocks[1].text, "List the files")
        XCTAssertEqual(blocks[1].detail, "ls -la")
        XCTAssertEqual(blocks[1].result, "README.md")
        XCTAssertEqual(blocks[2].text, "I added `README.md`.")
    }

    func testAToolWaitsForItsResult() {
        var transcript = transcript(prompt, toolUse)
        XCTAssertNil(transcript.blocks.last?.result)
        transcript.append(lines: toolResult)
        XCTAssertEqual(transcript.blocks.last?.result, "README.md")
        XCTAssertEqual(transcript.blocks.count, 2)
    }

    func testTheSameLineTwiceShowsOnce() {
        XCTAssertEqual(transcript(prompt, prompt, reply, reply).blocks.count, 2)
    }

    func testLinesThatAreNotYoursOrClaudesAreLeftOut() {
        let meta = #"{"parentUuid":"u1","isSidechain":false,"type":"user","isMeta":true,"message":{"role":"user","content":"Caveat"},"uuid":"m1"}"#
        let side = #"{"parentUuid":"u1","isSidechain":true,"type":"user","message":{"role":"user","content":"Subagent prompt"},"uuid":"s1"}"#
        let reminder = #"{"parentUuid":"u1","isSidechain":false,"type":"user","message":{"role":"user","content":"<system-reminder>x</system-reminder>"},"uuid":"r1"}"#
        XCTAssertTrue(transcript(meta, side, reminder, "not json", #"{"type":"mode"}"#).blocks.isEmpty)
    }

    func testASlashCommandShowsAsTyped() {
        let typed = ReaderTranscript.typed("<command-message>clear</command-message>\n<command-name>/clear</command-name>\n<command-args></command-args>")
        XCTAssertEqual(typed?.text, "/clear")
        XCTAssertEqual(ReaderTranscript.typed("[Request interrupted by user]")?.note, true)
        XCTAssertNil(ReaderTranscript.typed("<local-command-stdout>ok</local-command-stdout>"))
        XCTAssertEqual(ReaderTranscript.typed("<view-context id=\"1\">\n{}\n</view-context>\n\nbuild it")?.text, "build it")
        XCTAssertNil(ReaderTranscript.typed("<task-notification>never closed"))
    }

    func testToolTitlesUsePlainWords() {
        XCTAssertEqual(ReaderTranscript.tool(name: "Read", input: ["file_path": "/a/b/NOTES.md"]).title, "Read NOTES.md")
        let edit = ReaderTranscript.tool(name: "Edit", input: ["file_path": "/a/README.md", "old_string": "a\nb", "new_string": "c"])
        XCTAssertEqual(edit.title, "Edit README.md")
        XCTAssertEqual(edit.detail, "- a\n- b\n+ c")
        XCTAssertEqual(ReaderTranscript.tool(name: "mcp__docs__search", input: [:]).title, "search (docs)")
    }

    func testOnlyTheNewestBlocksStay() {
        var transcript = ReaderTranscript()
        let lines = (0..<(ReaderTranscript.maxBlocks + 5)).map {
            #"{"isSidechain":false,"type":"user","message":{"role":"user","content":"n\#($0)"},"uuid":"u\#($0)"}"#
        }
        transcript.append(lines: lines.joined(separator: "\n"))
        XCTAssertEqual(transcript.blocks.count, ReaderTranscript.maxBlocks)
        XCTAssertEqual(transcript.blocks.first?.text, "n5")
    }

    // MARK: The Mac's reply

    func testTheHeaderCarriesTheSessionTheSizeAndTheState() {
        let reply = ReaderSource.parse("KESSIK-READER abc-1 5120 busy 1\n\(prompt)\n\(reply)\n")
        XCTAssertEqual(reply?.sessionID, "abc-1")
        XCTAssertEqual(reply?.size, 5120)
        XCTAssertEqual(reply?.status, "busy")
        XCTAssertEqual(reply?.fresh, true)
        XCTAssertEqual(transcript(reply?.lines ?? "").blocks.count, 2)
    }

    func testAPaneWithoutClaudeCodeHasNoReply() {
        XCTAssertNil(ReaderSource.parse("KESSIK-READER none\n"))
        XCTAssertNil(ReaderSource.parse(""))
    }

    func testTheCommandQuotesTheSessionName() {
        let command = ReaderSource.command(session: "it's", sessionID: nil, offset: 0)
        XCTAssertTrue(command.contains("/bin/sh -c '"))
        XCTAssertFalse(command.contains("=it's:"))
    }

    // MARK: Markdown

    func testAReplyIsCutIntoParagraphsItemsAndCode() {
        let text = "## Result\nOne line\nand the next.\n\n- first\n  more\n2. second\n\n```\nlet a = 1\n```\n| a | b |\n|---|---|"
        XCTAssertEqual(ReaderMarkdown.pieces(text), [
            .heading("Result"),
            .paragraph("One line\nand the next."),
            .item(marker: "•", text: "first more", depth: 0),
            .item(marker: "2.", text: "second", depth: 0),
            .code("let a = 1"),
            .code("| a | b |\n|---|---|"),
        ])
    }

    func testAnOpenFenceStillShowsItsCode() {
        XCTAssertEqual(ReaderMarkdown.pieces("```swift\nlet a = 1"), [.code("let a = 1")])
    }

    // MARK: The menu's question

    func testTheMenuCarriesTheQuestionAboveIt() {
        let menu = ClaudeMenu(screen: [
            "────────────",
            " Do you want to make this edit to",
            " README.md?",
            " ❯ 1. Yes",
            "   2. No, and tell Claude what to do differently (esc)",
            "",
            " Esc to cancel · Tab to amend",
        ])
        XCTAssertEqual(menu?.question, "Do you want to make this edit to README.md?")
        XCTAssertEqual(menu?.options.count, 2)
    }

    /// Newer Claude Code writes the menu hint in lower case (item 122). The reader showed no
    /// question for a job that waited at "Do you want to proceed?" because the hint did not match.
    func testALowerCaseHintStillFindsTheMenu() {
        let menu = ClaudeMenu(screen: [
            "╌╌╌╌╌╌╌╌╌╌╌╌",
            " Do you want to proceed?",
            " ❯ 1. Yes",
            "   2. Yes, and always allow access to /Users/me/Dev",
            "      eloper/sandbox/kessik-test from this project",
            "   3. No",
            "",
            " tab to amend · esc to cancel",
        ])
        XCTAssertEqual(menu?.question, "Do you want to proceed?")
        XCTAssertEqual(menu?.options.map(\.number), [1, 2, 3])
        // "esc to interrupt" shows while Claude works; a typed list in the input box is no menu.
        XCTAssertNil(ClaudeMenu(screen: ["❯ 1. one", "  2. two", "", " esc to interrupt"]))
    }
}
