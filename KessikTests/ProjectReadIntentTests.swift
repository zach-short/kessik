import XCTest
@testable import Kessik

final class ProjectReadIntentTests: XCTestCase {
    private let projects = ["PineHarbor", "lunar-garden", "demo"]

    func testOpenWorkThenShortNameThenNoName() {
        var previous: String? = "demo"
        for text in ["Open work is pineharbor", "Pin board", "Show the board"] {
            XCTAssertTrue(ProjectReadIntent.mentionsBoard(text), text)
            let request = ProjectReadIntent.resolve(text, names: projects, previous: previous)
            XCTAssertEqual(request, BoardRequest(project: "PineHarbor"), text)
            previous = request?.project
        }
    }

    func testReadTyposAndPoliteFormsBeforeAndAfterSync() {
        for text in ["Open work in lunar garden", "Can you please show me the open work for Lunar Garden?",
                     "Could you list open work on lunar-garden, please?", "Shwo the lunar garden baord",
                     "Raed the lunar-gardne board", "Lunargrden bord", "Show the board for luner-garden",
                     "Please open the lun board", "Show me open work is lunar-garden",
                     "What work is open in lunar-garden?", "What open work is there for lunar garden?",
                     "Oepn wrok ni lunar-garden", "Show boadrs for lunar-garden"] {
            XCTAssertTrue(ProjectReadIntent.mentionsBoard(text), text)
            XCTAssertEqual(ProjectReadIntent.resolve(text, names: [], previous: "demo"), BoardRequest(project: ""), text)
            XCTAssertEqual(ProjectReadIntent.resolve(text, names: projects, previous: "demo"),
                           BoardRequest(project: "lunar-garden"), text)
        }
    }

    func testExactNameWinsAndAmbiguityNeverUsesPrevious() {
        let names = ["pine", "pine-harbor", "pine-hills", "dome", "demo", "dame"]
        XCTAssertEqual(ProjectReadIntent.resolve("pine board", names: names, previous: "demo"),
                       BoardRequest(project: "pine"))
        for text in ["Pin board", "Show domee-x board", "Show the board for dume", "Open work is meadow",
                     "Show board for pi", "Open work in pine h"] {
            XCTAssertEqual(ProjectReadIntent.resolve(text, names: names, previous: "demo"), BoardRequest(project: ""), text)
        }
        XCTAssertEqual(ProjectReadIntent.resolve("Show studio3 board", names: ["studio2"], previous: "studio2"),
                       BoardRequest(project: ""))
        XCTAssertEqual(ProjectReadIntent.resolve("Show the board", names: names, previous: "gone"),
                       BoardRequest(project: ""))
        XCTAssertEqual(ProjectReadIntent.resolve("Show the board", names: names, previous: nil),
                       BoardRequest(project: ""))
    }

    func testExactReadsPreserveRowNumbersAndFilters() {
        for text in ["Show board rows for lunar garden", "Read row #143 in demo.", "demo board row 3",
                     "Show board rows", "Read row 143", "Read demo's board", "List all rows for demo",
                     "Can you see my boards?", "What board rows are open in demo?", "- Show the demo board",
                     "1. Show the demo board", "Can you read board rows now?", "Read PASSOFF.md in demo"] {
            let exact = BoardRequest.parse(text, names: projects)
            XCTAssertNotNil(exact, text)
            XCTAssertEqual(ProjectReadIntent.resolve(text, names: projects, previous: nil), exact, text)
        }
        XCTAssertEqual(ProjectReadIntent.resolve("List all rows", names: projects, previous: "demo"),
                       BoardRequest(project: "demo", openOnly: false))
        XCTAssertEqual(ProjectReadIntent.resolve("Show board for studio2", names: ["studio2"], previous: nil),
                       BoardRequest(project: "studio2"))
    }

    func testOtherRequestsNeverBecomeReads() {
        for text in ["Do not read the demo board", "Never open work in demo", "Do not shwo the baord",
                     "\"Show the demo board\"", "Read 'demo' board", "Read \u{201C}demo\u{201D} board",
                     "Task in demo: Update the board", "Fix board", "Delete demo board", "Start row 143 in demo",
                     "Run row 3 in demo", "Read row 3 in demo and start", "Show board for demo and lunar-garden",
                     "Open work in demo then close it", "Show the board; stop", "Show the board\nStart row 8",
                     "Show board row #1O in demo", "Read row -8 in demo", "Show the demo board 2 or 3",
                     "Tell me about the demo board", "How do I create a board?", "Open the door", "Search mail", "I have open work in demo"] {
            XCTAssertFalse(ProjectReadIntent.mentionsBoard(text), text)
            XCTAssertNil(ProjectReadIntent.resolve(text, names: projects, previous: "demo"), text)
        }
    }
}
