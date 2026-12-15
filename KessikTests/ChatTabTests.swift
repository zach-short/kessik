import SwiftUI
import XCTest
@testable import Kessik

/// Item 130: the drawer's Everything row shows the primary thread, and every place has its color.
@MainActor
final class ChatDrawerTests: XCTestCase {
    private let macA = UUID()
    private let macB = UUID()

    private func conv(_ id: Int, _ title: String, _ updated: String) -> Assistant.Conversation {
        Assistant.Conversation(id: id, title: title, updatedAt: updated)
    }

    private var convs: [Assistant.Conversation] {
        [conv(1, "Old", "2026-12-01T10:00:00Z"), conv(2, "New", "2026-12-09T10:00:00Z")]
    }

    func testDrawerShowsProgressOnlyWhileWaitingForFirstStatus() {
        let chats = ChatList()
        XCTAssertFalse(chats.waitingForStatus)
        chats.loading = true
        XCTAssertTrue(chats.waitingForStatus)

        chats.health = Assistant.Health(primaryModel: true, routerModel: true, load: [], diskFreeGb: 120,
                                        loopMode: "shadow", jobsRunning: 0)
        chats.loading = false
        chats.loading = true
        XCTAssertFalse(chats.waitingForStatus)
        chats.health?.primaryModel = false
        XCTAssertFalse(chats.waitingForStatus)

        chats.health = nil
        chats.error = "Unavailable"
        XCTAssertFalse(chats.waitingForStatus)
    }

    func testEverythingShowsTheNewestChatAndClosesPushedPages() {
        var state = ChatTabState(mac: macA)
        state.open(conv: 1, mac: macA)
        state.path = [.deleted]
        state.openPrimary(convs, mac: macA)
        XCTAssertEqual(state.shown.convID, 2)
        XCTAssertEqual(state.shown.mac, macA)
        XCTAssertTrue(state.path.isEmpty)
        XCTAssertTrue(state.touched)
    }

    func testEverythingKeepsTheChatOnScreenWhenItIsThePrimary() {
        var state = ChatTabState(mac: macA)
        state.open(conv: 2, mac: macA)
        let instance = state.shown.instance
        state.openPrimary(convs, mac: macA)
        XCTAssertEqual(state.shown.instance, instance)
    }

    func testEverythingWithNoChatsKeepsTheEmptyChat() {
        var state = ChatTabState(mac: macA)
        let instance = state.shown.instance
        state.openPrimary([], mac: macA)
        XCTAssertNil(state.shown.convID)
        XCTAssertEqual(state.shown.instance, instance)
        // Another Mac gets its own empty chat.
        state.openPrimary([], mac: macB)
        XCTAssertNil(state.shown.convID)
        XCTAssertEqual(state.shown.mac, macB)
        XCTAssertNotEqual(state.shown.instance, instance)
    }

    /// Item 110's guard: a chat being deleted is never the primary, so a send never reaches it.
    func testEverythingSkipsAChatBeingDeleted() {
        var state = ChatTabState(mac: macA)
        state.beginDelete([2], mac: macA)
        state.openPrimary(convs, mac: macA)
        XCTAssertEqual(state.shown.convID, 1)
        XCTAssertEqual(state.aimSend(activeMac: macA), state.shown.instance)
        XCTAssertEqual(state.shown.convID, 1)
        state.endDelete([2])
        state.openPrimary(convs, mac: macA)
        XCTAssertEqual(state.shown.convID, 2)
    }

    /// The projects are the repo names, sorted without case.
    func testProjectsAreTheRepoNamesSorted() {
        let parsed = [["name": "sandbox", "path": "/a/sandbox"], ["name": "Kessik", "path": "/a/Kessik"],
                      ["name": "home-server", "path": "/a/home-server"], ["path": "/a/no-name"]]
        XCTAssertEqual(ChatList.repoNames(parsed), ["home-server", "Kessik", "sandbox"])
    }

    /// At most eight projects, then "All projects".
    func testTheDrawerListsEightProjectsThenAllProjects() {
        let three = ["a", "b", "c"]
        XCTAssertEqual(ChatList.drawerProjects(three).shown, three)
        XCTAssertFalse(ChatList.drawerProjects(three).more)
        let eight = (1...8).map { "repo\($0)" }
        XCTAssertEqual(ChatList.drawerProjects(eight).shown, eight)
        XCTAssertFalse(ChatList.drawerProjects(eight).more)
        let nine = eight + ["repo9"]
        XCTAssertEqual(ChatList.drawerProjects(nine).shown, eight)
        XCTAssertTrue(ChatList.drawerProjects(nine).more)
        XCTAssertTrue(ChatList.drawerProjects([]).shown.isEmpty)
    }

    /// Two requests for the same project are not equal, so the Tasks tab applies the second too.
    func testEachTasksRequestIsNew() {
        XCTAssertNotEqual(TasksGroupRequest(repo: "kessik"), TasksGroupRequest(repo: "kessik"))
    }

    /// The three places the drawer shows have three different colors, and none is the gray of
    /// plain text.
    func testThePlacesHaveTheirOwnColors() {
        let tints = [ShellPlace.drafts, .aboutMe, .sessions].map { UIColor(DrawerTint.of($0)) }
        XCTAssertEqual(Set(tints.map(\.description)).count, 3)
        for tint in tints {
            XCTAssertNotEqual(tint, UIColor(Theme.textSecondary))
        }
        XCTAssertEqual(DrawerTint.of(.sessions), Theme.online)
    }
}

/// Item 127: the Chat tab is Everything, the one primary thread. It opens by the mini's `primary`
/// id, a send names Everything or null and never an earlier chat, the chat pages 150 at a time, an
/// earlier chat is read only, and a mini older than home-server item 218 keeps item 130's rule.
@MainActor
final class PrimaryThreadTests: XCTestCase {
    private let macA = UUID()
    private let macB = UUID()

    private func conv(_ id: Int, _ title: String, _ updated: String) -> Assistant.Conversation {
        Assistant.Conversation(id: id, title: title, updatedAt: updated)
    }

    private func message(_ id: Int) -> Assistant.Message {
        Assistant.Message(id: id, role: "assistant", text: "Hello", cardId: nil, createdAt: "2026-12-11T10:00:00Z", card: nil)
    }

    /// Everything (id 3) is not the newest chat here; it still opens, by its id.
    private var convs: [Assistant.Conversation] {
        [conv(3, "Everything", "2026-12-01T10:00:00Z"), conv(8, "Earlier", "2026-12-09T10:00:00Z")]
    }

    func testEverythingOpensByThePrimaryID() {
        var state = ChatTabState(mac: macA)
        state.open(conv: 8, mac: macA)
        state.path = [.deleted]
        state.openPrimary(convs, primary: 3, mac: macA)
        XCTAssertEqual(state.shown.convID, 3)
        XCTAssertTrue(state.path.isEmpty)
        // Everything on screen keeps its screen.
        let instance = state.shown.instance
        state.openPrimary(convs, primary: 3, mac: macA)
        XCTAssertEqual(state.shown.instance, instance)
    }

    /// The first load puts Everything at the root. An empty root takes the id in place, so a send
    /// already aimed at it still lands; a stand-in chat at the root gives way.
    func testTheFirstLoadShowsEverything() {
        var state = ChatTabState(mac: macA)
        let aimed = state.aimSend(activeMac: macA)
        state.openNewest(convs, primary: 3, mac: macA)
        XCTAssertEqual(state.shown.convID, 3)
        XCTAssertEqual(state.shown.instance, aimed)

        var other = ChatTabState(mac: macA)
        other.openNewest(convs, mac: macA)
        XCTAssertEqual(other.shown.convID, 8)
        other.openNewest(convs, primary: 3, mac: macA)
        XCTAssertEqual(other.shown.convID, 3)
        // Another Mac gets its own Everything.
        other.openPrimary([], primary: 1, mac: macB)
        XCTAssertEqual(other.shown.convID, 1)
        XCTAssertEqual(other.shown.mac, macB)
    }

    /// A send names Everything, or null when the mini has not named it yet. It never names an
    /// earlier chat, even when one is on screen.
    func testASendUsesNullOrThePrimaryAndNeverAnEarlierChat() {
        XCTAssertEqual(ChatOutbox.sendConv(shown: 3, primary: 3), 3)
        XCTAssertEqual(ChatOutbox.sendConv(shown: 8, primary: 3), 3)
        XCTAssertNil(ChatOutbox.sendConv(shown: nil, primary: nil))
        let null = ChatOutbox.sendPayload("hi", shown: nil, primary: nil)
        XCTAssertTrue(null["conv"] is NSNull)
        XCTAssertEqual(null["text"] as? String, "hi")
        XCTAssertEqual(ChatOutbox.sendPayload("hi", shown: 8, primary: 3)["conv"] as? Int, 3)
    }

    /// An earlier chat is pushed over Everything. A send closes it and goes to Everything at the
    /// root, never to the earlier chat.
    func testAnEarlierChatNeverTakesASend() {
        var state = ChatTabState(mac: macA)
        state.openPrimary(convs, primary: 3, mac: macA)
        let root = state.shown.instance
        state.openEarlier(conv: 8, mac: macA)
        XCTAssertEqual(state.shown.convID, 3)
        guard case .chat(let pushed) = state.path.last else { return XCTFail("The earlier chat is pushed") }
        XCTAssertEqual(pushed.convID, 8)
        let outbox = ChatOutbox()
        outbox.submit("hello")
        outbox.route(to: state.aimSend(activeMac: macA))
        XCTAssertTrue(state.path.isEmpty)
        XCTAssertNil(outbox.take(for: pushed.instance))
        XCTAssertEqual(outbox.take(for: root), "hello")
        // A chat being deleted is not opened.
        state.beginDelete([8], mac: macA)
        state.openEarlier(conv: 8, mac: macA)
        XCTAssertTrue(state.path.isEmpty)
    }

    /// An earlier chat has no chat box: the box steps aside, and the chat is read only.
    func testAnEarlierChatHasNoComposer() {
        XCTAssertTrue(AssistantRoute.chat(ChatTarget(convID: 8, mac: macA)).hidesSharedBox)
        XCTAssertTrue(ChatView.isReadOnly(earlier: true, replyReadOnly: nil))
        XCTAssertTrue(ChatView.isReadOnly(earlier: false, replyReadOnly: true))
        XCTAssertFalse(ChatView.isReadOnly(earlier: false, replyReadOnly: false))
        XCTAssertFalse(ChatView.isReadOnly(earlier: false, replyReadOnly: nil))
        XCTAssertEqual(ChatOutbox.earlierLine, "This is an earlier chat. Send your message in Everything.")
    }

    /// The fixed refusals show as they are, and the text goes back into the box.
    func testTheFixedRefusalsKeepTheDraft() {
        for fixed in [ChatOutbox.earlierReadOnly, ChatOutbox.channelReadOnly] {
            let outbox = ChatOutbox()
            outbox.draft = "typed since"
            XCTAssertTrue(outbox.refused("hello", message: "ValueError: " + fixed))
            XCTAssertEqual(outbox.draft, "hello\ntyped since")
            XCTAssertEqual(outbox.notice, fixed)
            XCTAssertEqual(ChatOutbox.refusal("ValueError: " + fixed), fixed)
        }
        let outbox = ChatOutbox()
        XCTAssertFalse(outbox.refused("hello", message: "ValueError: empty message"))
        XCTAssertEqual(outbox.draft, "")
    }

    /// The first page is the newest 150; each older page asks for `before` the cursor the mini
    /// gave (the oldest id loaded), and paging stops when `older` is null.
    func testPagingAsksBeforeTheOldestAndStopsAtTheEnd() throws {
        let first = ChatPaging.first(conv: 3)
        XCTAssertEqual(first.numbers, [3, 0])
        XCTAssertEqual(first.payload as NSDictionary, ["limit": 150])
        XCTAssertTrue(try AssistantRequest.line("conv", first.numbers, payload: first.payload).hasPrefix("conv 3 0 "))

        let json = #"{"ok": true, "messages": [{"id": 151, "role": "assistant", "text": "a", "card_id": null, "created_at": "x"}, {"id": 152, "role": "user", "text": "b", "card_id": null, "created_at": "x"}], "turn": null, "read_only": false, "older": 151}"#
        let page = try AssistantLink.decode(AssistantReply.ConvPage.self, from: json)
        XCTAssertEqual(page.older, page.messages.first?.id)
        XCTAssertEqual(page.readOnly, false)
        let next = try XCTUnwrap(ChatPaging.older(conv: 3, cursor: page.older))
        XCTAssertEqual(next.before, 151)
        XCTAssertEqual(next.payload as NSDictionary, ["limit": 150, "before": 151])

        let last = try AssistantLink.decode(AssistantReply.ConvPage.self,
                                            from: #"{"ok": true, "messages": [], "turn": null, "read_only": false, "older": null}"#)
        XCTAssertNil(last.older)
        XCTAssertNil(ChatPaging.older(conv: 3, cursor: last.older))
    }

    /// An older page goes above, once; the newest page read again keeps the older pages above it.
    func testPagesJoinInOrder() {
        let loaded = [message(151), message(152)]
        XCTAssertEqual(ChatPaging.prepend([message(150), message(151)], to: loaded).map(\.id), [150, 151, 152])
        let again = ChatPaging.replaceNewest([message(152), message(153)], in: [message(150), message(151), message(152)])
        XCTAssertEqual(again.map(\.id), [150, 151, 152, 153])
        XCTAssertEqual(ChatPaging.replaceNewest([], in: loaded).map(\.id), [151, 152])
    }

    /// A mini older than home-server item 218: `convs` names no primary, so Everything is the
    /// newest chat (item 130's stand-in), and a send names the chat on screen as before.
    func testAnOldMiniKeepsTheStandInRule() throws {
        let reply = try AssistantLink.decode(AssistantReply.ConvList.self,
                                             from: #"{"ok": true, "convs": [{"id": 8, "title": "A", "updated_at": "2026-12-09T10:00:00Z", "last": null}]}"#)
        XCTAssertNil(reply.primary)
        XCTAssertNil(reply.convs.first?.readOnly)
        var state = ChatTabState(mac: macA)
        state.openPrimary(convs, primary: reply.primary, mac: macA)
        XCTAssertEqual(state.shown.convID, 8)
        XCTAssertEqual(ChatOutbox.sendConv(shown: 8, primary: nil), 8)

        let new = try AssistantLink.decode(AssistantReply.ConvList.self,
                                           from: #"{"ok": true, "convs": [{"id": 3, "title": "Everything", "updated_at": "x", "channel": "everything", "last": null, "read_only": false}], "primary": 3}"#)
        XCTAssertEqual(new.primary, 3)
        XCTAssertEqual(new.convs.first?.readOnly, false)
        XCTAssertTrue(AssistantRequest.verbs.contains("earlier-convs"))
    }

    /// A move of the chat box scrolls the chat down only for an owner within the slack of the end.
    func testDistanceToEndCountsTheBottomMargin() {
        // 1000 points of chat, 600 points shown, 100 points of margin under the box.
        XCTAssertEqual(ChatView.distanceToEnd(offset: 500, container: 600, content: 1000, bottom: 100), 0)
        XCTAssertEqual(ChatView.distanceToEnd(offset: 300, container: 600, content: 1000, bottom: 100), 200)
        XCTAssertLessThanOrEqual(ChatView.distanceToEnd(offset: 450, container: 600, content: 1000, bottom: 100), ChatView.endSlack)
        XCTAssertGreaterThan(ChatView.distanceToEnd(offset: 400, container: 600, content: 1000, bottom: 100), ChatView.endSlack)
    }
}

final class ProjectQuestionTests: XCTestCase {
    func testBoardListingShowsOpenWorkEvenWhenNoWorkerCanStart() {
        let rows = (1...5).map { id in
            BoardRequest.Row(id: id, title: "Check item \(id)", status: id == 1 ? "DONE" : "OPEN",
                             model: "Default", lane: "A", waits: "#6", files: "", prompt: nil,
                             blocker: "Waiting on #6.")
        }
        let board = BoardRequest.Board(source: "PASSOFF.md", rows: rows)
        let advice = BoardAdvice(project: "sample", question: "Open work is sample", board: board, listing: true)
        XCTAssertEqual(advice.openCount, 4)
        XCTAssertEqual(advice.readyCount, 0)
        XCTAssertEqual(advice.rows.map(\.id), [2, 3, 4])
        XCTAssertEqual(advice.rows.first?.blocker, "Waiting on #6.")
        XCTAssertNil(advice.rows.first?.reference)
    }

    func testBoardCardUsesOnlyCurrentOwnerContext() throws {
        let names = ["sample", "other"]
        let first = Assistant.Message(id: 1, role: "user", text: "Open work is sample", createdAt: "", tainted: false, topicId: 1)
        var latest = Assistant.Message(id: 3, role: "user", text: "Show the board", createdAt: "", tainted: false, topicId: 1)
        var reply = Assistant.Message(id: 4, role: "assistant", text: "Type \"Show the board\" in Chat and choose other.",
                                      createdAt: "", tainted: false, topicId: 1)
        func offer() -> BoardChatAction? { BoardChatAction.offer(in: [first, latest, reply], names: names) }
        XCTAssertEqual(offer()?.project, "sample")
        XCTAssertNil(offer()?.caption)
        XCTAssertEqual(BoardChatAction.offer(in: [first, latest, reply], names: ["other"])?.project, "")
        reply.text = "I cannot display the board directly. You must type Show the board in the Chat to open it on your phone."
        XCTAssertEqual(offer()?.project, "sample")
        reply.text = "Check the project."
        XCTAssertNil(offer())
        for choice in ["Show board rows", "Show the board"] {
            reply.choices = [choice]
            XCTAssertEqual(offer()?.project, "sample")
            XCTAssertEqual(offer()?.caption, reply.text)
        }
        reply.topicId = 2
        XCTAssertEqual(offer()?.project, "")
        reply.topicId = 1
        latest.text = "Open work is unknown"
        XCTAssertEqual(offer()?.project, "")
        reply.tainted = true
        XCTAssertNil(offer())
        reply.tainted = false
        reply.choices = ["Start row 1"]
        XCTAssertNil(offer())
    }

    func testBoardRankingAndFollowUpKeepTheRecommendedOrder() throws {
        let stamp = String(repeating: "b", count: 64)
        func row(_ id: Int, _ title: String, unlocks: Int = 0, status: String = "OPEN") -> BoardRequest.Row {
            .init(id: id, title: title, status: status, model: "Default", lane: "A", waits: "-", files: "",
                  prompt: nil, tier: "Default", stamp: stamp, unlocks: unlocks)
        }
        var held = row(1, "Chat sync", unlocks: 5)
        held.blocker = "Waiting on #2"
        let closed = row(3, "Closed work", status: "DONE")
        let board = BoardRequest.Board(source: "PASSOFF.md", rows: [
            held, row(5, "Chat recovery"), row(8, "Settings", unlocks: 2), closed, row(4, "Audio")
        ])
        let question = "What should we work on next in sample?"
        XCTAssertTrue(BoardAdvice.requested(question))
        XCTAssertTrue(BoardAdvice.requested("Recommend a board row for sample"))
        XCTAssertFalse(BoardAdvice.requested("Review the README in sample"))
        XCTAssertFalse(BoardAdvice.requested("Task in sample: Fix the board"))
        let answer = BoardAdvice(project: "sample", question: question, board: board)
        XCTAssertEqual(answer.openCount, 4)
        XCTAssertEqual(answer.rows.map(\.id), [8, 4, 5])
        let busy = Assistant.Job(id: 10, session: "job-10", repo: "sample", path: "/sample", tier: "Default",
                                 model: "opus", task: "Implement board row 8. Check the file.", status: "started", updatedAt: "now")
        XCTAssertEqual(BoardRequest.activeRow(busy, project: "sample"), 8)
        XCTAssertNil(BoardRequest.activeRow(busy, project: "other"))
        XCTAssertEqual(BoardAdvice(project: "sample", question: question, board: board, jobs: [busy]).rows.map(\.id), [4, 5])
        XCTAssertTrue(answer.reason(answer.rows[0]).contains("2 other rows"))
        let focused = BoardAdvice(project: "sample", question: "What should we work on in sample for chat?", board: board)
        XCTAssertEqual(focused.rows.map(\.id), [5, 8, 4])
        XCTAssertEqual(BoardAdvice.start("do the second one", names: ["sample"], previous: focused)?.number, 8)
        XCTAssertNil(BoardAdvice.start("do the second one", names: ["sample"], previous: nil))
        XCTAssertNil(BoardAdvice.start("do not start row 8 in sample", names: ["sample"], previous: answer))
        XCTAssertEqual(BoardAdvice.start("start row 8 in sample", names: ["sample"], previous: nil),
                       BoardRequest(project: "sample", number: 8))
        XCTAssertEqual(BoardAdvice.start("start sample row 8", names: ["sample"], previous: nil)?.project, "sample")
        XCTAssertEqual(BoardAdvice.start("start row 8 in other", names: ["sample"], previous: answer)?.project, "")
        XCTAssertEqual(BoardAdvice.start("start row 8", names: ["sample"], previous: nil, lastProject: "sample")?.project, "sample")
        XCTAssertTrue(BoardAdvice.followUp("Which row do you recommend?"))
        XCTAssertFalse(BoardAdvice.followUp("What should we work on in another project?"))
        var recent = row(3, "Recent topic")
        recent.recent = 2
        let topics = BoardRequest.Board(source: board.source, rows: [row(1, "Older topic"), recent])
        XCTAssertEqual(BoardAdvice(project: "sample", question: question, board: topics).rows.first?.id, 3)
    }

    func testBoardApprovalNeedsTheSamePromptAssignmentAndStatus() throws {
        let stamp = String(repeating: "a", count: 64)
        var row = BoardRequest.Row(id: 7, title: "Private title", status: "OPEN", model: "Mechanical",
                                   lane: "B", waits: "-", files: "file", prompt: "Private prompt",
                                   tier: "Mechanical", stamp: stamp)
        let snapshot = try XCTUnwrap(row.inspection(project: "sample"))
        XCTAssertEqual(Set(snapshot.keys), ["name", "flags", "row", "tier", "stamp"])
        XCTAssertFalse(String(describing: snapshot).contains("Private"))
        var card = Assistant.Card(id: 3, repo: "sample", path: "/sample", tier: "Mechanical",
                                  task: "Implement board row 7.", warnings: [], status: "proposed",
                                  writer: "board-row", messageId: 8, boardRef: "7:" + stamp)
        XCTAssertEqual(card.boardRequest?.number, 7)
        XCTAssertEqual(row.approval(card)?["ref"] as? String, row.reference)
        card.tier = "Default"
        XCTAssertNil(row.approval(card))
        card.tier = "Mechanical"
        row.stamp = String(repeating: "b", count: 64)
        XCTAssertNil(row.approval(card))
        row.stamp = stamp
        row.blocker = "Waiting on #4"
        XCTAssertNil(row.approval(card))
    }

    func testBoardReadsRequireOneExplicitProjectAndNoExtraInstruction() {
        let names = ["sample", "sample-app", "demo"]
        func parse(_ text: String) -> BoardRequest? { BoardRequest.parse(text, names: names) }
        XCTAssertEqual(parse("Show board rows for sample app"), BoardRequest(project: "sample-app"))
        XCTAssertEqual(parse("Read row #143 in demo."), BoardRequest(project: "demo", number: 143))
        XCTAssertEqual(parse("Show me the sample board"), BoardRequest(project: "sample"))
        XCTAssertEqual(parse("Show board rows"), BoardRequest(project: ""))
        XCTAssertEqual(parse("Read row 143"), BoardRequest(project: "", number: 143))
        XCTAssertEqual(parse("Read sample's board"), BoardRequest(project: "sample"))
        XCTAssertEqual(parse("List all rows for demo")?.openOnly, false)
        XCTAssertEqual(parse("demo board row 3")?.number, 3)
        XCTAssertNil(parse("Show board rows for sample and demo"))
        XCTAssertNil(parse("Run row 3 in demo"))
        XCTAssertNil(parse("Read row 3 in demo and start"))
        XCTAssertNil(parse("Task in demo: Add a new board"))
    }

    func testPhoneRecommendationKeepsBoardIntentBeforeAndAfterProjectSync() {
        let question = "What should we work on next in kessik"
        let projects = ["kessik", "kessik-test", "automachy"]
        let board = BoardRequest(project: "kessik")
        let picker = BoardRequest(project: "")
        XCTAssertEqual(BoardAdvice.recommendation(question, names: [], previous: "automachy"), picker)
        XCTAssertEqual(BoardAdvice.recommendation(question, names: projects, previous: "automachy"), board)
        XCTAssertEqual(BoardAdvice.recommendation("What should we\nwork on next in Kessik?", names: projects, previous: nil), board)
        XCTAssertEqual(BoardAdvice.recommendation("Which row do you recommend?", names: projects, previous: "kessik"), board)
        XCTAssertEqual(BoardAdvice.recommendation(question + " and automachy", names: projects, previous: nil), picker)
        XCTAssertNil(BoardAdvice.recommendation("What should I do about lunch?", names: projects, previous: nil))
        XCTAssertNil(BoardAdvice.recommendation("Test chat continuity", names: projects, previous: nil))
        XCTAssertEqual(BoardAdvice.start("Start row 140 in Kessik", names: projects, previous: nil),
                       BoardRequest(project: "kessik", number: 140))
    }

    func testBoardRequestsFromThePhone() {
        let picker = BoardRequest(project: "")
        let board = BoardRequest(project: "kessik")
        for text in ["can you read board rows now?", "Can you see my boards?", "Show board rows"] {
            XCTAssertEqual(BoardRequest.parse(text, names: []), picker, text)
        }
        for text in ["- Show the Kessik board", "What's on the Kessik board?", "Can you read the Kessik board now?",
                     "What board rows are open in Kessik?", "  1.  Show the  Kessik board"] {
            XCTAssertEqual(BoardRequest.parse(text, names: ["kessik", "kessik-test"]), board, text)
        }
        XCTAssertEqual(BoardRequest.parse("- Show the Kessik board", names: []), picker)
        for text in ["Do not read the Kessik board", "Read row 3 in Kessik and start", "search mail",
                     "Fix board", "Task in kessik: Update the board"] {
            XCTAssertNil(BoardRequest.parse(text, names: ["kessik"]), text)
        }
    }

    func testBoardDetailCannotCrossRowsOrLeakIntoTheIndex() {
        let row = #"{"id":12,"title":"Check setup","status":"OPEN","model":"Light","lane":"A","waits":"-","files":"README.md","prompt":"Test only"}"#
        let result = #"{"source":"PASSOFF.md","rows":[\#(row)]}"#
        let detail = BoardRequest(project: "example", number: 12)
        XCTAssertEqual(detail.decode(result)?.rows.first?.prompt, "Test only")
        XCTAssertNil(BoardRequest(project: "example").decode(result))
        XCTAssertNil(BoardRequest(project: "example", number: 11).decode(result))
        XCTAssertNil(detail.decode(result.replacingOccurrences(of: row, with: row + "," + row)))
        XCTAssertNil(detail.decode(result.replacingOccurrences(of: "PASSOFF.md", with: "other.md")))
    }

    @MainActor func testProjectDraftNeverSendsOrOverwritesAnExistingDraft() {
        let outbox = ChatOutbox()
        outbox.prepareProjectDraft("Task in demo: ", project: "demo")
        XCTAssertTrue(outbox.wantsFocus)
        outbox.prepareProjectDraft("Show the example board", project: "example")
        XCTAssertEqual(outbox.draft, "Task in demo: ")
        XCTAssertEqual(outbox.draftProject, "demo")
        XCTAssertNil(outbox.pending)
    }

    func testApprovalRequiresTheExactReviewedTextAndModel() {
        let card = Assistant.Card(id: 4, repo: "demo", path: "/example/demo", tier: "Default",
                                  task: "Add focused tests.", warnings: [], status: "proposed")
        var job = Assistant.JobSpec(id: 4, session: "job-4", repo: card.repo, path: card.path,
                                    tier: card.tier, model: "opus", task: card.task)
        XCTAssertTrue(JobStart.reviewed(job, card: card, edits: nil))
        job.model = "haiku"
        XCTAssertFalse(JobStart.reviewed(job, card: card, edits: nil))
        job.tier = "Light"
        job.task = "Update a fixture."
        let edits = ["task": job.task, "tier": "Light"]
        XCTAssertTrue(JobStart.reviewed(job, card: card, edits: edits))
        job.task += " And push."
        XCTAssertFalse(JobStart.reviewed(job, card: card, edits: edits))
        job.task = edits["task"]!
        job.path += "/nested"
        XCTAssertFalse(JobStart.reviewed(job, card: card, edits: edits))
    }

    func testSpokenNameAndAmbiguity() {
        let names = ["sample", "sample-app", "demo"]
        XCTAssertEqual(ProjectInspection.resolve("Change something in the sample app repo readme", names: names), "sample-app")
        XCTAssertNil(ProjectInspection.resolve("Update demo and sample-app", names: names))
        XCTAssertNil(ProjectInspection.resolve("Fix samples", names: names))
        XCTAssertEqual(ProjectInspection.project("go ahead", previous: ["Use demo instead", "sample-app"], names: names), "demo")
        XCTAssertNil(ProjectInspection.project("show choices for demo and sample-app", previous: ["demo"], names: names))
        XCTAssertNil(ProjectInspection.project("go ahead", previous: ["demo and sample-app", "demo"], names: names))
        XCTAssertNil(ProjectInspection.project("go ahead", previous: ["What is on my calendar?", "demo"], names: names))
        XCTAssertEqual(ProjectInspection.project("go ahead", previous: ["You pick", "demo"], names: names), "demo")
    }

    func testInspectionOnlyForwardsKnownEvidence() throws {
        let report = #"{"flags":["board"],"evidence":[["board",42,"frames","both"],["commit",2,"sync","all"]],"title":"Private"}"#
        let result = try XCTUnwrap(ProjectInspection.snapshot(report, name: "sample"))
        XCTAssertEqual(result["name"] as? String, "sample")
        XCTAssertEqual((result["evidence"] as? [[Any]])?.count, 2)
        XCTAssertNil(result["title"])
        for invalid in ["Private", "frames with extra text", "audio\n"] {
            XCTAssertNil(ProjectInspection.snapshot(report.replacingOccurrences(of: "frames", with: invalid), name: "sample"))
        }
        for (value, invalid) in [("42", "-1"), ("42", "1000000"), (",2,", ",23,"), ("commit", "message"),
                                 ("both", "other"), ("sync", "notes"), ("all", "windows")] {
            XCTAssertNil(ProjectInspection.snapshot(report.replacingOccurrences(of: value, with: invalid), name: "sample"))
        }
    }

    func testChoicesStayWithTheAssistantInACleanTopic() throws {
        let raw = #"{"ok":true,"messages":[{"id":12,"role":"assistant","text":"Which change?","created_at":"today","choices":["Add tests","Update docs"],"tainted":false}]}"#
        var m = try XCTUnwrap(AssistantLink.decode(AssistantReply.Conv.self, from: raw).messages.first)
        XCTAssertEqual(m.replies, ["Add tests", "Update docs"])
        m.tainted = true
        XCTAssertTrue(m.replies.isEmpty)
        m.tainted = nil
        XCTAssertTrue(m.replies.isEmpty)
        m.tainted = false
        m.role = "user"
        XCTAssertTrue(m.replies.isEmpty)
    }
}
