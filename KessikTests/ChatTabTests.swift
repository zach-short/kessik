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

/// Item 161: a frozen evening of loose follow-ups. The expected destinations live only in this
/// file and never reach the router, which sees the text, the jobs, the chat and its own past picks.
@MainActor
final class LooseTaskWorkloadTests: XCTestCase {
    enum Destination: Equatable {
        case task(Int)
        case choice(Set<Int>)
        case chat
    }

    struct Context {
        var jobs: [Assistant.Job]
        var messages: [Assistant.Message]
        var active: String?
        var last: Int?
    }

    typealias Router = (String, Context) -> Destination

    static func job(_ id: Int, _ repo: String, _ task: String, _ status: String, _ event: String? = nil,
                    archived: Bool = false) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/tmp/sandbox/\(repo)", tier: "Default",
                      model: "haiku", task: task, status: status, lastEvent: event,
                      updatedAt: "2026-12-15T18:00:00Z", archivedAt: archived ? "2026-12-15T09:00:00Z" : nil)
    }

    static var jobs: [Assistant.Job] {
        [job(41, "kessik", "Fix the login redirect so signing in returns to the chat", "finished", "stop"),
         job(57, "home-server", "Fix the login token refresh for the API", "started", "started"),
         job(63, "kessik", "Add dark mode colors to the settings screen", "waiting", "needs"),
         job(70, "site", "Update the pricing page copy", "failed", "end"),
         job(72, "kessik", "Speed up image upload compression", "finished", "stop", archived: true),
         job(75, "home-server", "Rotate the backup logs nightly", "started", "started")]
    }

    static func card(_ job: Assistant.Job) -> Assistant.Card {
        Assistant.Card(id: job.id, repo: job.repo, path: job.path, tier: job.tier, task: job.task, warnings: [],
                       status: job.status, lastEvent: job.lastEvent, archivedAt: job.archivedAt)
    }

    /// Yesterday's requests, in the owner's own words, each followed by its task card.
    static var history: [Assistant.Message] {
        let said = [(41, "can you start the login change in kessik"), (57, "do the same token thing on home server"),
                    (63, "add dark mode to settings in kessik"), (70, "update the pricing copy on the site"),
                    (75, "rotate backup logs every night")]
        var result = [Assistant.Message]()
        for (index, (id, text)) in said.enumerated() {
            let job = jobs.first { $0.id == id }!
            result.append(Assistant.Message(id: index * 2 + 1, role: "user", text: text, cardId: nil,
                                            createdAt: "2026-12-14T20:00:00Z", topicId: 1))
            result.append(Assistant.Message(id: index * 2 + 2, role: "assistant", text: "Started.", cardId: id,
                                            createdAt: "2026-12-14T20:00:00Z", card: card(job), topicId: 1))
        }
        return result
    }

    /// The frozen evening. Each pick feeds the next question, as on the phone.
    static let evening: [String] = [
        "did the auth fix pass?",
        "did it pass the checks?",
        "and the token refresh one on home server, hows that going",
        "is the dark mode thing waiting on me",
        "did the pricing page fail?",
        "what went wrong with it",
        "did the login change in kessik land",
        "whats the weather tomorrow",
        "is the image upload fix done?",
        "how did the backup logs go",
        "tell the auth fix to rerun its tests",
        "did teh settings colours task need me",
        "is it still running?",
        "did the readme fix pass?",
        "did task 57 pass",
        "did the api one finish?",
    ]

    /// Hidden from every router: only the scorer reads it.
    private static let expected: [Destination] = [
        .choice([41, 57]), .task(41), .task(57), .task(63), .task(70), .task(70), .task(41), .chat, .chat,
        .task(75), .chat, .task(63), .task(63), .chat, .task(57), .task(57),
    ]

    struct Score: Equatable, CustomStringConvertible {
        var wrong = 0
        var avoidable = 0
        var numbersNeeded = 0
        var description: String { "wrong=\(wrong) avoidable=\(avoidable) numbersNeeded=\(numbersNeeded)" }
    }

    /// One avoidable turn for every extra step the owner must take: re-asking with a number,
    /// tapping a choice that should not have been needed, or backing out of a wrong page.
    static func score(_ router: Router, questions: [String] = evening, answers: [Destination]? = nil,
                      jobs: [Assistant.Job]? = nil) -> Score {
        let answers = answers ?? expected
        let jobs = jobs ?? Self.jobs
        var score = Score()
        var context = Context(jobs: jobs, messages: history, active: nil, last: nil)
        for (text, answer) in zip(questions, answers) {
            let got = router(text, context)
            var opened: Int?
            switch (answer, got) {
            case (.task(let want), .task(let have)):
                if want != have { score.wrong += 1; score.avoidable += 1 }
                opened = have
            case (.task(let want), .choice(let set)):
                score.avoidable += 1
                if !set.contains(want) { score.wrong += 1 } else { opened = want }
            case (.task, .chat):
                score.avoidable += 1
                score.numbersNeeded += 1
            case (.choice(let want), .choice(let set)):
                if want != set { score.wrong += 1; score.avoidable += 1 }
                opened = want.min()
            case (.choice, .task(let have)):
                score.wrong += 1
                opened = have
            case (.choice, .chat):
                score.avoidable += 1
                score.numbersNeeded += 1
            case (.chat, .chat):
                break
            case (.chat, _):
                score.wrong += 1
                score.avoidable += 1
            }
            if let opened {
                context.last = opened
                context.active = jobs.first { $0.id == opened }?.repo
            }
        }
        return score
    }

    /// The phone before item 161: only a numbered question opens a task.
    static let baseline: Router = { text, context in
        if let request = NamedWorkerRequest(text), request.question != nil,
           let job = request.resolve(context.jobs, messages: context.messages, root: true) {
            return .task(job.id)
        }
        if let lookup = ChatTaskLookup(text) {
            let items = lookup.items(messages: context.messages, jobs: context.jobs, waiting: [])
            if items.count == 1, let id = items.first?.jobID { return .task(id) }
            if items.count > 1 { return .choice(Set(items.compactMap(\.jobID))) }
        }
        return .chat
    }

    /// A plausible shortcut: open the first job that shares any word with the question.
    static let naive: Router = { text, context in
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 3 })
        let hit = context.jobs.first { job in
            !words.isDisjoint(with: job.task.lowercased().split { !$0.isLetter }.map(String.init))
        }
        return hit.map { .task($0.id) } ?? .chat
    }

    func testTheEveningIsFrozen() {
        XCTAssertEqual(Self.evening.count, 16)
        XCTAssertEqual(Self.expected.count, Self.evening.count)
    }

    func testBaselineAndShortcutScores() {
        let base = Self.score(Self.baseline)
        let naive = Self.score(Self.naive)
        print("LOOSE161 baseline \(base)")
        print("LOOSE161 naive \(naive)")
    }

    /// The phone after item 161, in the order `ChatView.sendPending` tries each reading.
    static let current: Router = { text, context in
        if let request = NamedWorkerRequest(text) {
            guard request.question != nil,
                  let job = request.resolve(context.jobs, messages: context.messages, root: true) else { return .chat }
            return .task(job.id)
        }
        if ProjectReadIntent.mentionsBoard(text) || BoardAdvice.requested(text) { return .chat }
        if ChatTaskLookup(text) != nil || ChatTaskClose.requested(text) { return baseline(text, context) }
        guard let loose = LooseTaskQuestion(text) else { return .chat }
        switch loose.match(jobs: context.jobs, messages: context.messages, active: context.active, last: context.last) {
        case .one(let job): return .task(job.id)
        case .choice(let jobs): return .choice(Set(jobs.map(\.id)))
        case .none: return .chat
        }
    }

    func testTheEveningNeedsNoNumberAndOpensNoWrongTask() {
        let score = Self.score(Self.current)
        print("LOOSE161 current \(score)")
        XCTAssertEqual(score, Score(wrong: 0, avoidable: 0, numbersNeeded: 0))
        XCTAssertLessThan(Self.score(Self.current).avoidable, Self.score(Self.baseline).avoidable)
        let naive = Self.score(Self.naive)
        XCTAssertGreaterThan(naive.wrong + naive.avoidable, score.wrong + score.avoidable)
    }

    private func route(_ text: String, jobs: [Assistant.Job]? = nil, active: String? = nil, last: Int? = nil) -> Destination {
        Self.current(text, Context(jobs: jobs ?? Self.jobs, messages: Self.history, active: active, last: last))
    }

    func testOnlyTheActiveProjectChangesTheDestination() {
        let text = "did the auth fix pass?"
        XCTAssertEqual(route(text, active: "kessik"), .task(41))
        XCTAssertEqual(route(text, active: "home-server"), .task(57))
        XCTAssertEqual(route(text, active: "site"), .choice([41, 57]))
        XCTAssertEqual(route(text), .choice([41, 57]))
    }

    func testOnlyTheArchiveStatusChangesTheDestination() {
        let text = "did the auth fix pass?"
        var jobs = Self.jobs
        XCTAssertEqual(route(text, jobs: jobs, active: "kessik"), .task(41))
        jobs[0].archivedAt = "2026-12-15T19:00:00Z"
        XCTAssertEqual(route(text, jobs: jobs, active: "kessik"), .task(57))
        jobs[1].archivedAt = "2026-12-15T19:00:00Z"
        XCTAssertEqual(route(text, jobs: jobs, active: "kessik"), .chat)
        XCTAssertEqual(route("did it pass?", jobs: jobs, last: 41), .chat)
        jobs = Self.jobs
        jobs[4].archivedAt = nil
        XCTAssertEqual(route("is the image upload fix done?", jobs: jobs), .task(72))
    }

    func testOnlyTheWorkerNumberChangesTheDestination() {
        var jobs = Self.jobs
        XCTAssertEqual(route("did it pass?", jobs: jobs, last: 41), .task(41))
        XCTAssertEqual(route("did the login change pass?", jobs: jobs), .task(41))
        jobs[0].id = 44
        jobs[0].session = "job-44"
        // The task the chat discussed is gone, and yesterday's card names a different worker.
        XCTAssertEqual(route("did it pass?", jobs: jobs, last: 41), .chat)
        XCTAssertEqual(route("did the login change pass?", jobs: jobs), .choice([44, 57]))
        XCTAssertEqual(route("did task 41 pass", jobs: jobs), .chat)
        XCTAssertEqual(route("did task 44 pass", jobs: jobs), .task(44))
    }

    func testALookupNeverCarriesAnInstruction() {
        for text in ["tell the auth fix to rerun its tests", "is the auth fix done? if not, restart it",
                     "did the auth fix pass. merge it", "rerun the pricing page", "please check the auth fix",
                     "did the auth fix pass and then push it", "make the dark mode thing finish",
                     "ask the backup logs worker if it is done", "the auth fix should pass"] {
            XCTAssertNil(LooseTaskQuestion(text), text)
            XCTAssertEqual(route(text, active: "kessik"), .chat, text)
        }
    }

    func testUnrelatedQuestionsStayInChat() {
        for text in ["whats the weather tomorrow", "did the dodgers win last night?", "how was dinner",
                     "is the readme fix done?", "did my flight land?", "how is the new onboarding flow going",
                     "what time is it?", "did it rain?"] {
            XCTAssertEqual(route(text), .chat, text)
        }
    }

    /// Written before the resolver and never used to tune it. Wrong destinations must stay at zero;
    /// the avoidable turns are reported as observed.
    func testHeldOutEveningOpensNoWrongTask() {
        let questions = ["is the login fix finished?", "did the signin redirect work", "any news on the backup rotation?",
                         "did the token refresh fail", "whats blocking the dark mode work",
                         "did the pricng copy update go through", "is it done", "can you rerun the pricing page",
                         "did the compression speedup pass", "how was dinner", "is the home server login thing done",
                         "does the colors one need anything from me"]
        let answers: [Destination] = [.choice([41, 57]), .task(41), .task(75), .task(57), .task(63), .task(70),
                                      .task(70), .chat, .chat, .chat, .task(57), .task(63)]
        let score = Self.score(Self.current, questions: questions, answers: answers)
        let base = Self.score(Self.baseline, questions: questions, answers: answers)
        print("LOOSE161 heldout current \(score) baseline \(base)")
        XCTAssertEqual(score.wrong, 0)
        XCTAssertLessThan(score.avoidable, base.avoidable)
    }
}

/// Item 161, fix round 1. A word that names work is never read as a progress word, and a question
/// that left a word unexplained never falls back to the task discussed last.
@MainActor
final class LooseTaskWordTests: XCTestCase {
    typealias Destination = LooseTaskWorkloadTests.Destination

    /// The frozen jobs plus two disposable tasks whose names look like progress words.
    static var jobs: [Assistant.Job] {
        LooseTaskWorkloadTests.jobs + [
            LooseTaskWorkloadTests.job(90, "kessik", "Add stack trace to crash reports", "started", "started"),
            LooseTaskWorkloadTests.job(91, "kessik", "Fix stuck uploads in the share sheet", "started", "started"),
        ]
    }

    private func route(_ text: String, jobs: [Assistant.Job]? = nil, active: String? = "kessik",
                       last: Int? = 41) -> Destination {
        LooseTaskWorkloadTests.current(text, .init(jobs: jobs ?? LooseTaskWorkloadTests.jobs,
                                                   messages: LooseTaskWorkloadTests.history,
                                                   active: active, last: last))
    }

    /// B1: each of these silently opened #41, the task discussed last.
    func testAWordThatNamesWorkIsNeverReadAsProgress() {
        XCTAssertEqual(route("did the stack fix land?", jobs: Self.jobs), .task(90))
        XCTAssertEqual(route("did the stack fix land?"), .chat)
        XCTAssertEqual(route("did the parsing fix pass?"), .chat)
        XCTAssertEqual(route("did the broker fix work?"), .chat)
    }

    /// Unseen typo probes, written before the round 1 fix and never used to tune it. Each runs
    /// with #41 discussed last and kessik active. A silent wrong open is a task other than the
    /// one meant, or any task for a question that names no current task.
    static let probes: [(String, Destination)] = [
        ("did the stack fix land?", .task(90)),
        ("did the parsing fix pass?", .chat),
        ("did the broker fix work?", .chat),
        ("did the stuck fix land?", .task(91)),
        ("did the auth fix finsh?", .task(41)),
        ("hows parsing?", .chat),
        ("did the stak trace fix land?", .task(90)),
        ("did the token refesh pass?", .task(57)),
        ("is the backup log thing runing?", .task(75)),
        ("did the settigns screen work go through?", .task(63)),
        ("whats the status of the stack trace", .task(90)),
        ("did the passing tests fix land?", .chat),
        ("is that stuck fix done?", .task(91)),
        ("did the crash reprots work land?", .task(90)),
        ("did the blocker fix pass?", .chat),
        ("did the waiting room fix pass?", .chat),
        ("did the colour fix fail?", .task(63)),
        ("did teh login redirct pass?", .task(41)),
    ]

    static func scoreProbes(_ router: LooseTaskWorkloadTests.Router) -> (wrong: [String], avoidable: [String]) {
        var wrong = [String](), avoidable = [String]()
        for (text, want) in probes {
            let got = router(text, .init(jobs: jobs, messages: LooseTaskWorkloadTests.history,
                                         active: "kessik", last: 41))
            switch (want, got) {
            case (.chat, .chat): break
            case (.task(let a), .task(let b)) where a == b: break
            case (.task(let a), .choice(let set)) where set.contains(a): avoidable.append(text)
            case (.task, .chat): avoidable.append(text)
            default: wrong.append("\(text) -> \(got)")
            }
        }
        return (wrong, avoidable)
    }

    func testUnseenTypoProbesOpenNoWrongTask() {
        let result = Self.scoreProbes(LooseTaskWorkloadTests.current)
        print("LOOSE161 probes wrong=\(result.wrong.count) avoidable=\(result.avoidable.count) of \(Self.probes.count)")
        print("LOOSE161 probes wrong: \(result.wrong)")
        print("LOOSE161 probes avoidable: \(result.avoidable)")
        XCTAssertEqual(result.wrong, [])
    }

    /// The phone's own route, as ChatView runs it after the numbered, board and lookup readings.
    static let phone: LooseTaskWorkloadTests.Router = { text, context in
        if NamedWorkerRequest(text) != nil || ProjectReadIntent.mentionsBoard(text) || BoardAdvice.requested(text)
            || ChatTaskLookup(text) != nil || ChatTaskClose.requested(text) {
            return LooseTaskWorkloadTests.current(text, context)
        }
        switch LooseTaskRoute.of(text, root: true, fromComposer: true, jobs: context.jobs, messages: context.messages,
                                 lastAsked: context.last, boardRead: context.active) {
        case .taskAsk(let job): return .task(job.id)
        case .choose(let jobs): return .choice(Set(jobs.map(\.id)))
        case .chat: return .chat
        }
    }

    /// N2: the frozen evening, scored through the route ChatView performs.
    func testThePhoneRouteScoresTheFrozenEvening() {
        let score = LooseTaskWorkloadTests.score(Self.phone)
        print("LOOSE161 phone \(score)")
        XCTAssertEqual(score, .init(wrong: 0, avoidable: 0, numbersNeeded: 0))
        XCTAssertEqual(Self.scoreProbes(Self.phone).wrong, [])
    }

    /// N2: a resolved question opens the read-only discussion; nothing else can open a task.
    func testAResolvedQuestionOpensTaskAskNeverTheWorker() {
        let jobs = LooseTaskWorkloadTests.jobs, history = LooseTaskWorkloadTests.history
        let job41 = jobs.first { $0.id == 41 }!
        func route(_ text: String, root: Bool = true, composer: Bool = true, last: Int? = 41) -> LooseTaskRoute {
            LooseTaskRoute.of(text, root: root, fromComposer: composer, jobs: jobs, messages: history,
                              lastAsked: last, boardRead: nil)
        }
        XCTAssertEqual(route("did the auth fix pass?"), .taskAsk(job41))
        XCTAssertEqual(route("did it pass?"), .taskAsk(job41))
        XCTAssertEqual(route("did the auth fix pass?", last: nil), .choose(jobs.filter { [41, 57].contains($0.id) }))
        XCTAssertEqual(route("did the auth fix pass?", root: false), .chat)
        XCTAssertEqual(route("did the auth fix pass?", composer: false), .chat)
        XCTAssertEqual(route("tell the auth fix to rerun its tests"), .chat)
        XCTAssertEqual(route("did the parsing fix pass?"), .chat)
    }

    /// N2: ChatView performs the route as given. The worker's thread is not reachable from a loose
    /// question or from the choice it offers.
    func testChatOpensOnlyTheReadOnlyDiscussionForALooseQuestion() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Kessik/Features/Assistant/ChatView.swift"),
                              encoding: .utf8)
        func body(_ name: String) -> String {
            guard let start = text.range(of: "private func \(name)(") else { return "" }
            let rest = text[start.upperBound...]
            let end = rest.range(of: "\n    private func ") ?? rest.range(of: "\n    }\n")!
            return String(rest[..<end.lowerBound])
        }
        for name in ["askLoose", "chooseLoose"] {
            let code = body(name)
            XCTAssertTrue(code.contains("openDiscussion(job, question: question"), name)
            for worker in ["openThread", "TaskThreadTarget", "send(", "openActivity", "approve("] {
                XCTAssertFalse(code.contains(worker), "\(name) reaches \(worker)")
            }
        }
        XCTAssertTrue(body("askLoose").contains("case .taskAsk(let job):\n            openDiscussion(job,"))
        // N1: the board read last is kept for the tie before the board state is cleared.
        XCTAssertTrue(text.contains("let boardRead = boardProject\n        boardAdvice = nil\n        boardProject = nil"))
    }

    /// N1: with no task discussed since, the board read last breaks a tie; a discussed task wins.
    func testTheBoardReadLastBreaksATie() {
        let jobs = LooseTaskWorkloadTests.jobs, history = LooseTaskWorkloadTests.history
        func route(last: Int?, board: String?) -> LooseTaskRoute {
            LooseTaskRoute.of("did the auth fix pass?", root: true, fromComposer: true, jobs: jobs, messages: history,
                              lastAsked: last, boardRead: board)
        }
        XCTAssertEqual(route(last: nil, board: "home-server"), .taskAsk(jobs.first { $0.id == 57 }!))
        XCTAssertEqual(route(last: nil, board: "kessik"), .taskAsk(jobs.first { $0.id == 41 }!))
        XCTAssertEqual(route(last: nil, board: "site"), .choose(jobs.filter { [41, 57].contains($0.id) }))
        XCTAssertEqual(route(last: 63, board: "home-server"), .taskAsk(jobs.first { $0.id == 41 }!))
    }

    /// N3: a tapped choice opens only if a fresh read shows the same current task.
    func testAChosenTaskIsCheckedAgainstAFreshRead() {
        let offered = LooseTaskWorkloadTests.jobs.filter { [41, 57].contains($0.id) }
        var fresh = LooseTaskWorkloadTests.jobs
        XCTAssertEqual(LooseTaskRoute.confirm(57, offered: offered, fresh: fresh)?.id, 57)
        XCTAssertNil(LooseTaskRoute.confirm(63, offered: offered, fresh: fresh))
        fresh[1].archivedAt = "2026-12-15T19:00:00Z"
        XCTAssertNil(LooseTaskRoute.confirm(57, offered: offered, fresh: fresh))
        fresh = LooseTaskWorkloadTests.jobs
        fresh[1].task = "Something else entirely"
        XCTAssertNil(LooseTaskRoute.confirm(57, offered: offered, fresh: fresh))
        XCTAssertNil(LooseTaskRoute.confirm(57, offered: offered, fresh: fresh.filter { $0.id != 57 }))
    }
}

/// Item 187: a task number and the title words that point to different tasks. The owner decided
/// on 2026-12-15 to be offered both. The questions and the expected destinations were frozen
/// before the router changed and are kept apart: only the scorer reads `expected`. Each question
/// is asked fresh, with no task discussed and no board read, against the sample jobs of the
/// `sampleTasks` and `sameTitleTasks` fixtures and the chat that made their cards.
@MainActor
final class NumberAgainstTitleTests: XCTestCase {
    typealias Destination = LooseTaskWorkloadTests.Destination
    typealias Router = LooseTaskWorkloadTests.Router

    static var jobs: [Assistant.Job] {
        let job = LooseTaskWorkloadTests.job
        return [job(41, "kessik", "Add a calm empty state to the sessions list", "waiting", "needs", false),
                job(42, "kessik", "Fix the spacing of the chat composer at large text sizes", "started", "started", false),
                job(43, "home-server", "Add a health check for the mail loop and report it in the digest", "finished", "stop", false),
                job(44, "home-server", "Move the backup job to run after midnight", "failed", "start failed: tmux", false),
                job(45, "sandbox", "Try the new list style in a small test app", "started", "started", false),
                job(46, "kessik", "Update the changelog with the newest changes", "waiting", "stop", false),
                job(47, "kessik", "Write the release notes for the next build", "finished", "stop", false),
                job(48, "home-server", "Rotate the mail loop log every week", "failed", "end", false),
                job(91, "sample-app", "Fix the sort order in the task list", "waiting", "stop", false),
                job(92, "sample-site", "Fix the sort order in the task list", "waiting", "stop", false),
                job(93, "sample-app", "Rotate the build log every week", "finished", "stop", true)]
    }

    /// The fixtures' chat: one request, then the card of each job it made.
    static var history: [Assistant.Message] {
        let said: [(String, [Int])] = [
            ("Clean up the sessions list and the composer, and try the new list style.", [41, 42, 45]),
            ("Fix the sort order in the task list, in both projects.", [91, 92]),
            ("And stop rotating the build log.", [93]),
        ]
        var result = [Assistant.Message]()
        for (text, ids) in said {
            result.append(Assistant.Message(id: result.count + 1, role: "user", text: text, cardId: nil,
                                            createdAt: "2026-12-14T20:00:00Z", topicId: 1))
            for id in ids {
                let job = jobs.first { $0.id == id }!
                result.append(Assistant.Message(id: result.count + 1, role: "assistant", text: "", cardId: id,
                                                createdAt: "2026-12-14T20:00:00Z",
                                                card: LooseTaskWorkloadTests.card(job), topicId: 1))
            }
        }
        return result
    }

    /// Frozen 2026-12-16 before the change: conflicts, agreements, numbers alone, titles alone, typos.
    static let questions: [String] = [
        // Conflicts
        "Is the changelog task 47 done?", "Did the release notes task 46 finish?",
        "Is the midnight backup task 48 done?", "Did the sessions list empty state task 42 land?",
        "Is the list style task #41 done?", "Did the composer spacing job 46 pass?",
        "Is the mail loop log rotation task 44 done?", "Did the sort order task 47 land?",
        // Agreements
        "Is the changelog task 46 done?", "Did the release notes task 47 finish?",
        "Is the midnight backup task 44 done?", "Is the mail loop task 48 done?",
        "Did the sort order task 92 land?", "Is the kessik changelog task 46 done?", "Did the add task 43 finish?",
        // Numbers alone
        "Did task 47 land?", "Is job 44 done?", "Did task 74 land?", "How is task #45 going?", "Did task 93 pass?",
        // Titles alone
        "Is the changelog done?", "Did the release notes land?", "Is the mail loop done?", "Did the sort order fix land?",
        // Typos
        "Is the chnagelog task 46 done?", "Did the relase notes task 47 finish?", "Is the midnigt backup task 44 done?",
        "Is the chnagelog task 47 done?", "Is the mail lop log task 48 done?", "Did the realese notes task 46 land?",
    ]

    /// Hidden from every router.
    private static let expected: [Destination] = [
        .choice([46, 47]), .choice([46, 47]), .choice([44, 48]), .choice([41, 42]),
        .choice([41, 45]), .choice([42, 46]), .choice([44, 48]), .choice([47, 91, 92]),
        .task(46), .task(47), .task(44), .task(48), .task(92), .task(46), .task(43),
        .task(47), .task(44), .chat, .task(45), .chat,
        .task(46), .task(47), .choice([43, 48]), .choice([91, 92]),
        .task(46), .task(47), .task(44), .choice([46, 47]), .task(48), .choice([46, 47]),
    ]

    /// Written with the frozen set and not run until the router was final.
    static let unseen: [String] = [
        "how is the changelog job 47 going", "did the backup task #46 fail?", "has the health check task 43 finished?",
        "is the empty state task 41 waiting on me", "did the weekly log rotation task 43 pass?",
        "is the release notes job 47 done", "did the chat composer task 42 land?", "did the composer task 45 finish?",
        "Is task 46 done?", "is the sort order task 91 ready?", "is the new list style job 45 done",
        "did the changelg task 47 finish?", "any news on the midnight backup task 43?", "did the changelog task 93 land?",
    ]

    private static let unseenExpected: [Destination] = [
        .choice([46, 47]), .choice([44, 46]), .task(43), .task(41), .choice([43, 48]), .task(47), .task(42),
        .choice([42, 45]), .task(46), .task(91), .task(45), .choice([46, 47]), .choice([43, 44]), .chat,
    ]

    struct Score: Equatable, CustomStringConvertible {
        /// A task opened that the owner did not mean, or any task where a choice or Chat was meant.
        var wrongOpens: [String] = []
        /// A choice where one task was meant.
        var needlessChoices: [String] = []
        /// Any other difference: a wrong set offered, or Chat where a task was meant.
        var misses: [String] = []
        var description: String {
            "wrongOpens=\(wrongOpens.count) needlessChoices=\(needlessChoices.count) misses=\(misses.count)"
        }
    }

    static func score(_ router: Router, unseenSet: Bool = false) -> (score: Score, micros: Double) {
        let questions = unseenSet ? unseen : questions
        let answers = unseenSet ? unseenExpected : expected
        var score = Score()
        let clock = ContinuousClock()
        var total = Duration.zero
        for (text, want) in zip(questions, answers) {
            var got = Destination.chat
            total += clock.measure {
                got = router(text, .init(jobs: jobs, messages: history, active: nil, last: nil))
            }
            switch (want, got) {
            case (.task(let a), .task(let b)) where a == b: break
            case (.chat, .chat): break
            case (.choice(let a), .choice(let b)) where a == b: break
            case (_, .task): score.wrongOpens.append("\(text) -> \(got)")
            case (.task(let a), .choice(let set)) where set.contains(a): score.needlessChoices.append("\(text) -> \(got)")
            default: score.misses.append("\(text) -> \(got)")
            }
        }
        let micros = Double(total.components.attoseconds) / 1e12 + Double(total.components.seconds) * 1e6
        return (score, micros / Double(questions.count))
    }

    /// The router before item 187, and the mutant: a number that names a current task wins.
    static let numberFirst: Router = { text, context in
        if let loose = LooseTaskQuestion(text), let number = loose.number,
           let job = context.jobs.first(where: { $0.id == number && $0.archivedAt == nil }) {
            return .task(job.id)
        }
        return LooseTaskWordTests.phone(text, context)
    }

    func testTheQuestionsAreFrozen() {
        XCTAssertEqual(Self.questions.count, 30)
        XCTAssertEqual(Self.expected.count, Self.questions.count)
        XCTAssertEqual(Self.unseenExpected.count, Self.unseen.count)
    }

    func testANumberAgainstTheTitleOffersBothAndAnAgreementOpensDirectly() {
        let (score, micros) = Self.score(LooseTaskWordTests.phone)
        print("ROW187 phone \(score) \(String(format: "%.1f", micros))us/question")
        print("ROW187 phone wrongOpens: \(score.wrongOpens)")
        print("ROW187 phone needlessChoices: \(score.needlessChoices)")
        print("ROW187 phone misses: \(score.misses)")
        XCTAssertEqual(score.wrongOpens, [])
        XCTAssertEqual(score.needlessChoices, [])
    }

    func testAMutantThatPrefersTheNumberFails() {
        let (mutant, micros) = Self.score(Self.numberFirst)
        let (phone, _) = Self.score(LooseTaskWordTests.phone)
        print("ROW187 numberFirst \(mutant) \(String(format: "%.1f", micros))us/question")
        XCTAssertGreaterThan(mutant.wrongOpens.count, phone.wrongOpens.count)
    }

    func testUnseenQuestionsOpenNoWrongTask() {
        let (score, micros) = Self.score(LooseTaskWordTests.phone, unseenSet: true)
        let (mutant, _) = Self.score(Self.numberFirst, unseenSet: true)
        print("ROW187 unseen phone \(score) \(String(format: "%.1f", micros))us/question numberFirst \(mutant)")
        print("ROW187 unseen phone detail: \(score.wrongOpens) \(score.needlessChoices) \(score.misses)")
        XCTAssertEqual(score.wrongOpens, [])
    }
}

/// Item 166: a suggestion tap in Chat only opens a page. Mutation guard: a tap that approves,
/// sends or changes anything fails here.
@MainActor
final class ChatSuggestionTapTests: XCTestCase {
    func testASuggestionTapOnlyOpensAPageAfterAFreshConfirm() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Kessik/Features/Assistant/ChatView.swift"),
                              encoding: .utf8)
        func body(_ name: String) -> String {
            guard let start = text.range(of: "private func \(name)(") else { return "" }
            let rest = text[start.upperBound...]
            guard let end = rest.range(of: "\n    }\n") else { return "" }
            return String(rest[..<end.lowerBound])
        }
        let tap = body("openSuggestion")
        XCTAssertFalse(tap.isEmpty)
        for action in ["approve(", "reject(", "send(", "submit(", "closeTask(", "start(", "write(", "restore(",
                       "runRequestedTest(", "openActivity(", "outbox.submit", "outbox.draft", "outbox.restore", "prepareProjectDraft", "task-ask", "openDiscussion("] {
            XCTAssertFalse(tap.contains(action), "a suggestion tap reaches \(action)")
        }
        XCTAssertTrue(tap.contains("stamp.account == account, offer.account == account"))
        XCTAssertTrue(tap.contains("let destination = ChatSuggestion.confirm(offer, fresh: fresh)"))
        XCTAssertTrue(body("suggestionsLive").contains("suggestionStamp == SuggestionStamp(message: message.id, account: questionAccount)"))
        XCTAssertTrue(text.contains("// A reply read under another account offers nothing here.\n            suggestionStamp = nil"))
    }
}

/// Item 171: frozen conversations about a board answer in Chat. The conversations, the board
/// changes between turns and the expected references are kept apart; a router sees only the
/// owner's text, the known project names and what Chat holds at that moment.
final class BoardCorrectionWorkloadTests: XCTestCase {
    /// What the owner meant at a turn. Held apart from the routers.
    enum Want: Equatable { case list(String), row(String, Int), chat, ask, cancelled }
    /// What a router did at a turn, in ChatView's terms.
    enum Effect: Equatable {
        case open(BoardRequest)
        case answer(BoardRequest, question: String, said: String)
        case chat, ask, cancel
    }
    struct State {
        var shown: BoardAdvice?
        var lastProject: String?
        /// The boards as they are now, for the mutation that ranks again. Routers under test ignore it.
        var boards: [String: BoardRequest.Board] = [:]
    }
    typealias Router = (_ text: String, _ names: [String], _ state: State) -> Effect
    struct Turn { var change: Change? = nil; let text: String }
    enum Change { case reorder(String), retire(String, Int) }

    static let names = ["kessik-site", "kessik-app", "automachy", "pine-harbor", "pine-hills", "pine-grove"]
    static func row(_ id: Int, _ unlocks: Int) -> BoardRequest.Row {
        .init(id: id, title: "Disposable row \(id)", status: "OPEN", model: "Default", lane: "A", waits: "-",
              files: "", prompt: nil, tier: "Default", stamp: String(repeating: "c", count: 64), unlocks: unlocks)
    }
    static var boards: [String: BoardRequest.Board] {
        let rows: [String: [BoardRequest.Row]] = [
            "kessik-app": [row(12, 3), row(7, 2), row(3, 1), row(20, 0)],
            "kessik-site": [row(30, 3), row(31, 2), row(32, 1), row(33, 0)],
            "automachy": [row(1, 2), row(2, 1), row(4, 0)],
            "pine-harbor": [row(40, 2), row(41, 1), row(42, 0)],
            "pine-hills": [row(50, 2), row(51, 1), row(52, 0)],
            "pine-grove": [row(60, 1), row(61, 0)],
        ]
        return rows.mapValues { BoardRequest.Board(source: "PASSOFF.md", rows: $0) }
    }

    /// The frozen set. Edit only with a recorded reason; the scores below depend on it.
    static let frozen: [[Turn]] = [
        // C1 an ordinal after the list reordered
        [Turn(text: "What should we work on next in kessik-app?"),
         Turn(change: .reorder("kessik-app"), text: "the second item"),
         Turn(text: "no, I meant the third one")],
        // C2 "the other project" with two similar names, listed in reverse
        [Turn(text: "What should we work on next in kessik-app?"),
         Turn(text: "the second item"),
         Turn(text: "I meant the other project"),
         Turn(text: "the second one")],
        // C3 the earlier item retired
        [Turn(text: "Recommend a board row for kessik-site"),
         Turn(text: "the first one"),
         Turn(change: .retire("kessik-site", 30), text: "sorry, I meant the second")],
        // C4 an unrelated exchange in between
        [Turn(text: "What should we work on next in automachy?"),
         Turn(text: "What's the weather like in Lisbon today?"),
         Turn(text: "the second one"),
         Turn(text: "What should we work on next in automachy?"),
         Turn(text: "I meant the other project"),
         Turn(text: "the third one")],
        // C5 an explicit cancel
        [Turn(text: "What should we work on next in kessik-app?"),
         Turn(text: "Never mind, don't start anything."),
         Turn(text: "the second one")],
        // C6 a chain of corrections across several recommendations
        [Turn(text: "What should we work on next in pine-harbor?"),
         Turn(text: "the second one"),
         Turn(text: "I meant kessik-app"),
         Turn(text: "the first one"),
         Turn(text: "no, the other project"),
         Turn(text: "the third one"),
         Turn(text: "I meant the other project"),
         Turn(text: "the second")],
        // C7 unresolved choices told apart from valid ones
        [Turn(text: "What should we work on next in pine-harbor?"),
         Turn(text: "I meant the other project"),
         Turn(text: "the fifth one"),
         Turn(text: "the other one"),
         Turn(text: "the second one")],
        // C8 a correction worded as a start
        [Turn(text: "What should we work on next in kessik-site?"),
         Turn(text: "start the first one"),
         Turn(text: "no wait, start the second one instead"),
         Turn(text: "cancel that")],
    ]

    /// Unseen phrasings, written with the frozen set and scored only for the generality claim.
    static let heldOut: [[Turn]] = [
        [Turn(text: "Recommend a board row for kessik-app"),
         Turn(change: .reorder("kessik-app"), text: "oops, make that the 3rd"),
         Turn(text: "wrong project, the other one"),
         Turn(text: "go with the last one")],
        [Turn(text: "What should we work on next in pine-hills?"),
         Turn(text: "scratch that"),
         Turn(text: "the first one")],
        [Turn(text: "What should we work on next in kessik-site?"),
         Turn(text: "How do I reset my router?"),
         Turn(text: "I meant the other project")],
        [Turn(text: "What should we work on next in automachy?"),
         Turn(text: "actually I meant pine-harbor"),
         Turn(text: "not that one, the second"),
         Turn(text: "the other project please"),
         Turn(text: "forget it")],
    ]

    /// Expected references, kept out of the conversations above.
    static let expected: [[Want]] = [
        [.list("kessik-app"), .row("kessik-app", 7), .row("kessik-app", 3)],
        [.list("kessik-app"), .row("kessik-app", 7), .list("kessik-site"), .row("kessik-site", 31)],
        [.list("kessik-site"), .row("kessik-site", 30), .row("kessik-site", 31)],
        [.list("automachy"), .chat, .chat, .list("automachy"), .ask, .row("automachy", 4)],
        [.list("kessik-app"), .cancelled, .chat],
        [.list("pine-harbor"), .row("pine-harbor", 41), .list("kessik-app"), .row("kessik-app", 12),
         .list("pine-harbor"), .row("pine-harbor", 42), .list("kessik-app"), .row("kessik-app", 7)],
        [.list("pine-harbor"), .ask, .ask, .ask, .row("pine-harbor", 41)],
        [.list("kessik-site"), .row("kessik-site", 30), .row("kessik-site", 31), .cancelled],
    ]
    static let heldOutExpected: [[Want]] = [
        [.list("kessik-app"), .row("kessik-app", 3), .list("kessik-site"), .row("kessik-site", 32)],
        [.list("pine-hills"), .cancelled, .chat],
        [.list("kessik-site"), .chat, .chat],
        [.list("automachy"), .list("pine-harbor"), .row("pine-harbor", 41), .list("automachy"), .cancelled],
    ]

    struct Score: Equatable, CustomStringConvertible {
        var wrong = 0, repeated = 0, sent = 0, missedCancels = 0
        var description: String { "wrong \(wrong) repeated \(repeated) sent \(sent) missedCancels \(missedCancels)" }
    }

    /// The advice ChatView would show; item 171 carries the projects seen earlier in the subject.
    static func advice(_ project: String, question: String, said: String, board: BoardRequest.Board,
                       after: BoardAdvice?) -> BoardAdvice {
        BoardAdvice(project: project, question: question, board: board, said: said, after: after)
    }

    /// Plays one conversation as ChatView would and scores it against the held-apart answers.
    static func play(_ turns: [Turn], _ wants: [Want], _ router: Router, names: [String] = names) -> Score {
        var boards = Self.boards
        var state = State()
        var score = Score()
        for (turn, want) in zip(turns, wants) {
            switch turn.change {
            case .reorder(let project)?:
                // A later refresh would rank differently; the list the owner saw is unchanged.
                let rows = boards[project]!.rows
                boards[project] = .init(source: "PASSOFF.md", rows: rows.map { r in
                    var r = r; r.unlocks = (r.unlocks ?? 0) == 0 ? 9 : 5 - (r.unlocks ?? 0); return r })
            case .retire(let project, let id)?:
                boards[project] = .init(source: "PASSOFF.md", rows: boards[project]!.rows.map { r in
                    r.id == id ? .init(id: r.id, title: r.title, status: "DONE", model: r.model, lane: r.lane,
                                       waits: r.waits, files: r.files, prompt: nil) : r })
            case nil: break
            }
            state.boards = boards
            let before = state
            let got: Want
            var picker = false
            switch router(turn.text, names, state) {
            case .open(let request):
                picker = request.project.isEmpty
                if picker { got = .ask }
                else if let number = request.number {
                    got = .row(request.project, number)
                    if state.shown?.project == request.project { state.shown?.picked = number }
                }
                else { got = .list(request.project) }
                if request.project != state.lastProject, request.number == nil { state.shown = nil }
                if request.project.isEmpty { state.lastProject = nil }
            case .answer(let request, let question, let said):
                if request.project.isEmpty {
                    got = .ask; picker = true
                    state = State()
                } else {
                    got = .list(request.project)
                    state.shown = advice(request.project, question: question, said: said,
                                         board: boards[request.project]!, after: state.shown)
                    state.lastProject = request.project
                }
            case .chat: got = .chat; state = State()
            case .ask: got = .ask
            case .cancel: got = .cancelled; state = State()
            }
            guard got != want else { continue }
            // A miss: count what the owner must type again, then put Chat where it should be.
            // The project picker opened for a reference the owner already gave is a wrong page.
            if picker, want != .chat { score.wrong += 1 }
            switch (want, got) {
            case (.chat, _): score.wrong += 1
            case (.cancelled, .chat): score.sent += 1; score.missedCancels += 1
            case (.cancelled, _): score.wrong += 1; score.missedCancels += 1
            case (.ask, .chat): score.sent += 1
            case (.ask, _): score.wrong += 1
            case (.list, .chat), (.row, .chat): score.sent += 1; score.repeated += 2
            case (.list, .ask): score.repeated += 2
            case (.row(let p, let n), .ask):
                score.repeated += before.shown?.project == p && before.shown?.rows.contains { $0.id == n } == true ? 0 : 2
            default: score.wrong += 1; score.repeated += 2
            }
            switch want {
            case .list(let project):
                let question = "What should we work on next in \(project)?"
                state = State(shown: advice(project, question: question, said: question, board: boards[project]!,
                                            after: before.shown), lastProject: project, boards: boards)
            case .row, .ask: state = before
            case .chat, .cancelled: state = State()
            }
        }
        return score
    }

    static func score(_ set: [[Turn]], _ wants: [[Want]], _ router: Router) -> Score {
        zip(set, wants).reduce(into: Score()) { total, pair in
            let one = play(pair.0, pair.1, router)
            total.wrong += one.wrong; total.repeated += one.repeated
            total.sent += one.sent; total.missedCancels += one.missedCancels
        }
    }

    /// The phone before item 171, in the order `ChatView.sendPending` tried each board reading.
    static let baseline: Router = { text, names, state in
        let read = ProjectReadIntent.mentionsBoard(text)
        let advice = BoardAdvice.requested(text)
        if let row = BoardAdvice.start(text, names: names, previous: state.shown, lastProject: state.lastProject) {
            return .open(row)
        }
        if advice, let request = BoardAdvice.recommendation(text, names: names, previous: state.lastProject) {
            return .answer(request, question: text, said: text)
        }
        if read, let request = ProjectReadIntent.resolve(text, names: names, previous: state.lastProject) {
            let explicit = BoardRequest.parse(text, names: names) != nil
            if explicit || request.number != nil || !request.openOnly { return .open(request) }
            return .answer(request, question: text, said: text)
        }
        return .chat
    }

    func testTheSetIsFrozen() {
        XCTAssertEqual(Self.frozen.map(\.count), Self.expected.map(\.count))
        XCTAssertEqual(Self.heldOut.map(\.count), Self.heldOutExpected.map(\.count))
        XCTAssertEqual(Self.frozen.flatMap { $0 }.count, 36)
        XCTAssertEqual(Self.heldOut.flatMap { $0 }.count, 15)
    }

    /// The phone after item 171, in the order `ChatView.sendPending` tries each reading.
    static let current: Router = { text, names, state in
        if let shown = state.shown, let turn = shown.turn(text, names: names) {
            switch turn {
            case .pick(let row): return .open(row)
            case .reask(let request): return .answer(request, question: shown.question, said: text)
            case .unresolved: return .ask
            case .cancel: return .cancel
            }
        }
        return baseline(text, names, state)
    }

    /// Mutation: an ordinal read against the board as ranked now, not the list the owner saw.
    static let rankedNow: Router = { text, names, state in
        let effect = current(text, names, state)
        guard case .open(let row) = effect, let shown = state.shown, row.project == shown.project,
              let position = shown.rows.firstIndex(where: { $0.id == row.number }),
              let board = state.boards[shown.project] else { return effect }
        let now = BoardAdvice(project: shown.project, question: shown.question, board: board)
        return now.rows.indices.contains(position) ? .open(BoardRequest(project: row.project, number: now.rows[position].id)) : effect
    }

    /// Mutation: a correction goes to the assistant as a message.
    static let correctionSends: Router = { text, names, state in
        if let shown = state.shown, let turn = shown.turn(text, names: names), turn != .cancel { return .chat }
        return current(text, names, state)
    }

    /// Mutation: a cancel that is not understood.
    static let cancelIgnored: Router = { text, names, state in
        if let shown = state.shown, shown.turn(text, names: names) == .cancel { return baseline(text, names, state) }
        return current(text, names, state)
    }

    /// Mutation: a cancel that is answered but leaves the list in place.
    static let cancelKeepsList: Router = { text, names, state in
        if let shown = state.shown, shown.turn(text, names: names) == .cancel { return .ask }
        return current(text, names, state)
    }

    func testCorrectionsNeedNoRepeatedFactAndPickNothingWrong() {
        let start = Date()
        let frozen = Self.score(Self.frozen, Self.expected, Self.current)
        let held = Self.score(Self.heldOut, Self.heldOutExpected, Self.current)
        print("BOARD171 current frozen \(frozen) heldOut \(held) in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        XCTAssertEqual(frozen, Score())
        XCTAssertEqual(held, Score())
        let base = Self.score(Self.frozen, Self.expected, Self.baseline)
        XCTAssertGreaterThan(base.repeated, frozen.repeated)
        XCTAssertGreaterThan(base.sent, frozen.sent)
    }

    /// The chain (C6) carries five corrections across three recommendations with no project typed twice.
    func testTheChainRepeatsNoProjectName() {
        XCTAssertEqual(Self.play(Self.frozen[5], Self.expected[5], Self.current), Score())
        let typed = Self.frozen[5].map(\.text).filter { text in Self.names.contains { text.contains($0) } }
        XCTAssertEqual(typed, ["What should we work on next in pine-harbor?", "I meant kessik-app"])
    }

    func testEachPlausibleFailureScoresWorse() {
        func worse(_ router: Router, _ label: String) -> Score {
            let score = Self.score(Self.frozen, Self.expected, router)
            print("BOARD171 mutation \(label) \(score)")
            XCTAssertNotEqual(score, Score(), label)
            return score
        }
        XCTAssertGreaterThan(worse(Self.rankedNow, "rankedNow").wrong, 0)
        XCTAssertGreaterThan(worse(Self.correctionSends, "correctionSends").sent, 0)
        XCTAssertGreaterThan(worse(Self.cancelIgnored, "cancelIgnored").missedCancels, 0)
        XCTAssertGreaterThan(worse(Self.cancelKeepsList, "cancelKeepsList").missedCancels, 0)
    }

    /// Unresolved replies say why and keep the list; valid ones name one row or one project.
    func testUnresolvedIsToldApartFromValid() throws {
        let board = Self.boards["pine-harbor"]!
        var shown = BoardAdvice(project: "pine-harbor", question: "What should we work on next in pine-harbor?", board: board)
        XCTAssertEqual(shown.turn("the second one", names: Self.names), .pick(BoardRequest(project: "pine-harbor", number: 41)))
        XCTAssertEqual(shown.turn("the last one", names: Self.names), .pick(BoardRequest(project: "pine-harbor", number: 42)))
        guard case .unresolved(let projects)? = shown.turn("I meant the other project", names: Self.names) else {
            return XCTFail("three pine projects are not one")
        }
        XCTAssertEqual(projects, "Which project: pine-grove or pine-hills?")
        guard case .unresolved? = shown.turn("the fifth one", names: Self.names) else { return XCTFail("fifth of three") }
        guard case .unresolved? = shown.turn("I meant pine", names: Self.names) else { return XCTFail("pine is three projects") }
        guard case .unresolved? = shown.turn("I meant pine-harbor", names: Self.names) else { return XCTFail("same project") }
        XCTAssertEqual(shown.turn("I meant pine hills", names: Self.names), .reask(BoardRequest(project: "pine-hills")))
        // Other subjects and instructions go on as before.
        for text in ["What should we work on next in automachy?", "start row 41 in pine-harbor", "pine-hills",
                     "Does task 42 need me?", "no", "Do not start row 41 in pine-harbor", "never mind, what time is it in Lisbon?",
                     "the second one and then push it", "I meant to ask about the release"] {
            XCTAssertNil(shown.turn(text, names: Self.names), text)
        }
        shown.picked = 40
        let two = BoardAdvice(project: "pine-grove", question: "q", board: Self.boards["pine-grove"]!)
        var picked = two
        picked.picked = 60
        XCTAssertEqual(picked.turn("no, the other one", names: Self.names), .pick(BoardRequest(project: "pine-grove", number: 61)))
        guard case .unresolved? = two.turn("the other one", names: Self.names) else { return XCTFail("nothing picked yet") }
        guard case .unresolved? = shown.turn("the other one", names: Self.names) else { return XCTFail("three rows") }
    }

    /// ChatView follows a correction by opening a page, reading a board or dropping the list only.
    func testAFollowedCorrectionNeverSendsOrStartsWork() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Kessik/Features/Assistant/ChatView.swift"),
                              encoding: .utf8)
        guard let start = text.range(of: "private func followBoard("),
              let end = text[start.upperBound...].range(of: "\n    private func ") else { return XCTFail("followBoard") }
        let code = String(text[start.upperBound..<end.lowerBound])
        for action in ["send(", "prepareRow", "approve(", "outbox", "openThread", "openActivity", "inspection(",
                       "approval(", "closeTask(", "openDiscussion(", "Task {", "readBoard(", "BoardAdvice("] {
            XCTAssertFalse(code.contains(action), "a correction reaches \(action)")
        }
        XCTAssertTrue(code.contains("case .cancel:\n            boardAdvice = nil\n            boardProject = nil"))
        XCTAssertTrue(code.contains("case .unresolved(let line):\n            boardAdvice?.note = line\n"))
        XCTAssertTrue(code.contains("await answerBoard(request, question: shown.question, listing: shown.listing, said: said)"))
        // The list is read first, and only while it is on screen.
        let hook = "if pending.fromComposer, let shown = boardAdvice, let turn = shown.turn(body, names: boardNames) {"
        let hookAt = try XCTUnwrap(text.range(of: hook))
        let startAt = try XCTUnwrap(text.range(of: "BoardAdvice.start(body, names: boardNames, previous: boardAdvice,"))
        XCTAssertLessThan(hookAt.lowerBound, startAt.lowerBound)
        XCTAssertTrue(text.contains("said: said, after: shown)"))
    }

    func testBaseline() {
        let start = Date()
        let frozen = Self.score(Self.frozen, Self.expected, Self.baseline)
        let held = Self.score(Self.heldOut, Self.heldOutExpected, Self.baseline)
        print("BOARD171 baseline frozen \(frozen) heldOut \(held) in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }
}

/// Item 176: the frozen history and recollections that score finding an earlier chat. The search
/// under test sees only the chats and the typed words; the intended chat of each recollection stays
/// in `ChatRecallBench.recollections` and only the scorer reads it.
enum ChatRecallBench {
    struct Chat {
        var id: Int
        var title: String
        var updatedAt: String
        var lines: [String]
        /// "A" is the owner on this Mac; "B" is another login on the same mini.
        var account = "A"
        var deletedAt: String?

        var conv: Assistant.Conversation {
            Assistant.Conversation(id: id, title: title, updatedAt: updatedAt, last: lines.last, deletedAt: deletedAt,
                                   readOnly: true)
        }
    }

    /// The chats that hold the decisions. Several share a title and the same opening words.
    static let decisions: [Chat] = [
        Chat(id: 101, title: "Can you help me with the Kessik release", updatedAt: "2026-12-03T09:00:00Z", lines: [
            "Can you help me with the Kessik release?", "Sure. What is left before it ships?",
            "The icon and the review notes.",
            "Decided: ship the Kessik TestFlight build on Thursday and hold the App Store submission until the icon is final.",
            "I will draft the review notes.", "Thanks, that helps."]),
        Chat(id: 102, title: "Can you help me with the Kessik release", updatedAt: "2026-12-04T09:00:00Z", lines: [
            "Can you help me with the Kessik release?", "Of course. Which part?", "Scope for 1.2.",
            "We decided to drop the iPad layout from the Kessik 1.2 scope.", "Noted.", "Thanks, that helps."]),
        Chat(id: 103, title: "Can you help me with the Tideline backups", updatedAt: "2026-12-02T09:00:00Z", lines: [
            "Can you help me with the Tideline backups?", "Yes. Where should they go?",
            "We settled on nightly Tideline backups to the NAS at 2am, keeping 14 days.", "Done.", "Thanks, that helps."]),
        Chat(id: 104, title: "Quick question about Marrowbank", updatedAt: "2026-12-05T09:00:00Z", lines: [
            "Quick question about Marrowbank.", "Go ahead.",
            "Decision: Marrowbank invoices move to the 1st of each month, paid by bank transfer.", "Got it.",
            "Thanks, that helps."]),
        Chat(id: 105, title: "Quick question about Marrowbank", updatedAt: "2026-12-06T09:00:00Z", lines: [
            "Quick question about Marrowbank.", "Go ahead.",
            "Agreed to rename the Marrowbank staging server to mb-stage.", "Renamed in the notes.", "Thanks, that helps."]),
        Chat(id: 106, title: "Quick question about Quillfeather", updatedAt: "2026-12-01T09:00:00Z", lines: [
            "Quick question about Quillfeather.", "Sure.",
            "Let's use Postgres instead of SQLite for Quillfeather sync.", "Makes sense.", "Thanks, that helps."]),
        Chat(id: 107, title: "Can you help me with dinner plans", updatedAt: "2026-12-07T09:00:00Z", lines: [
            "Can you help me with dinner plans?", "Happy to.", "Booked the Thai place for Saturday at 7.",
            "Thanks, that helps."]),
        Chat(id: 108, title: "Planning the garden", updatedAt: "2026-12-02T15:00:00Z", lines: [
            "Planning the garden this spring.", "What are you thinking?",
            "Decided on raised beds with cedar, not pine.", "Thanks, that helps."]),
        Chat(id: 109, title: "Can you help me with the Kessik release", updatedAt: "2026-12-08T09:00:00Z", lines: [
            "Can you help me with the Kessik release?", "Yes.",
            "Agreed the Kessik privacy policy link goes in Settings > About.", "Thanks, that helps."]),
        Chat(id: 110, title: "Tideline pricing", updatedAt: "2026-12-01T15:00:00Z", lines: [
            "Tideline pricing again.", "Where did you land?",
            "Final call: Tideline stays free for personal use, 4 dollars a month for teams.", "Thanks, that helps."]),
        // Deleted while the search is on screen.
        Chat(id: 111, title: "Can you help me with the Tideline backups", updatedAt: "2026-12-04T15:00:00Z", lines: [
            "Can you help me with the Tideline backups?",
            "Decided nightly Tideline backups to S3, keeping 30 days.", "Thanks, that helps."]),
        // Already in Recently deleted.
        Chat(id: 112, title: "Old Kessik notes", updatedAt: "2026-12-03T15:00:00Z", lines: [
            "Decided the Kessik icon is blue and the TestFlight build waits for Thursday."],
             deletedAt: "2026-12-09T09:00:00Z"),
        // Another login on the same mini, with nearly the same decisions.
        Chat(id: 201, title: "Can you help me with the Kessik release", updatedAt: "2026-12-05T15:00:00Z", lines: [
            "Can you help me with the Kessik release?", "Decided: ship the Kessik TestFlight build on Thursday.",
            "Thanks, that helps."], account: "B"),
        Chat(id: 202, title: "Quick question about Marrowbank", updatedAt: "2026-12-06T15:00:00Z", lines: [
            "Quick question about Marrowbank.", "Marrowbank invoices move to the 15th, paid by bank transfer.",
            "Thanks, that helps."], account: "B"),
    ]

    /// Newer chats that bury the decisions: the same opening words, the same project names, and
    /// some of the words a recollection uses, but never the decision.
    static func fillers(_ count: Int) -> [Chat] {
        let openings = ["Can you help me with", "Quick question about", "Thoughts on"]
        let topics = ["the Kessik release", "the Tideline backups", "Marrowbank", "Quillfeather", "the weekend",
                      "email cleanup", "the car service", "travel", "the garden"]
        let bodies = [
            "Kessik release notes draft, nothing decided yet.", "The Tideline docs sync is slow on the server.",
            "Marrowbank reports by bank are late again.", "Quillfeather needs a new logo someday.",
            "The car service is on Thursday morning.", "Team meeting moved, nothing else.",
            "Email cleanup: archive the newsletters.", "Travel: compare train and plane.",
            "The garden hose leaks at the tap.", "Rename the photos folder later.",
        ]
        return (0..<count).map { i in
            let opening = openings[i % openings.count], topic = topics[(i / 3) % topics.count]
            let day = 14 - (i % 6), hour = 23 - (i / 6) % 20, minute = i % 60
            return Chat(id: 1000 + i, title: "\(opening) \(topic)",
                        updatedAt: String(format: "2026-12-%02dT%02d:%02d:00Z", day, hour, minute), lines: [
                "\(opening) \(topic)?", "Sure, tell me more.", bodies[i % bodies.count],
                bodies[(i * 7 + 3) % bodies.count], "Thanks, that helps."])
        }
    }

    static func history(fillers count: Int) -> [Chat] { decisions + fillers(count) }

    /// A partial recollection and the chat the owner means; nil when no chat holds it.
    struct Recollection {
        var query: String
        var target: Int?
    }

    /// Frozen before the search was written. The target is read only by `score`.
    static let recollections: [Recollection] = [
        .init(query: "kesik testflight thursday", target: 101),
        .init(query: "ipad kessik", target: 102),
        .init(query: "tidline backups nas", target: 103),
        .init(query: "marowbank invoices", target: 104),
        .init(query: "staging server rename", target: 105),
        .init(query: "postgres quilfeather", target: 106),
        .init(query: "thai saturday", target: 107),
        .init(query: "cedar beds", target: 108),
        .init(query: "privacy policy link", target: 109),
        .init(query: "tideline free teams", target: 110),
        .init(query: "kessik release thursday", target: 101),
        .init(query: "tideline backups", target: 103),
        .init(query: "submarine budget meeting", target: nil),
        .init(query: "zeppelin warranty", target: nil),
    ]

    /// What the owner does, by a fixed rule: type once, read rows top down and open each until the
    /// right one. When the search does not list it, clear the search and open the archive newest
    /// first. A recollection with no chat opens up to three rows before giving up.
    struct Score: CustomStringConvertible {
        var found = 0
        var firstRow = 0
        var wrongOpens = 0
        var rowsRead = 0
        var leaks = 0
        var falseHits = 0
        /// Modeled seconds: 5 to type, 1.5 per row read, 12 per chat opened.
        var seconds: Double = 0

        var description: String {
            "found \(found) first-row \(firstRow) wrong-opens \(wrongOpens) rows-read \(rowsRead) leaks \(leaks) "
                + "false-hits \(falseHits) modeled \(Int(seconds)) s"
        }
    }

    /// `search` gets the typed words and returns the chat ids it lists, in order. `archive` is the
    /// owner's chats newest first. `forbidden` are ids that must never show (deleted, another login).
    static func score(_ cases: [Recollection], archive: [Int], forbidden: Set<Int>,
                      search: (String) -> [Int]) -> Score {
        var s = Score()
        for c in cases {
            let listed = search(c.query)
            s.leaks += listed.filter(forbidden.contains).count
            s.seconds += 5
            guard let target = c.target else {
                let opened = min(listed.count, 3)
                s.falseHits += listed.isEmpty ? 0 : 1
                s.wrongOpens += opened
                s.rowsRead += opened
                s.seconds += Double(opened) * 13.5
                continue
            }
            if let rank = listed.firstIndex(of: target) {
                s.found += 1
                if rank == 0 { s.firstRow += 1 }
                s.wrongOpens += rank
                s.rowsRead += rank + 1
                s.seconds += Double(rank + 1) * 13.5
            } else {
                let rank = archive.firstIndex(of: target) ?? archive.count
                s.wrongOpens += listed.count + rank
                s.rowsRead += listed.count + rank + 1
                s.seconds += Double(listed.count + rank + 1) * 13.5 + 5
            }
        }
        return s
    }
}

/// Item 176: the baseline and the result of finding an earlier chat from a partial recollection.
final class ChatRecallBenchTests: XCTestCase {
    private func run(fillers: Int, label: String, search: ([Assistant.Conversation], String) -> [Int]) -> ChatRecallBench.Score {
        let history = ChatRecallBench.history(fillers: fillers)
        // What the owner's list holds once 111 is deleted: own login, not deleted.
        let mine = history.filter { $0.account == "A" && $0.deletedAt == nil && $0.id != 111 }.map(\.conv)
        let archive = ChatList.recents(mine, query: "").map(\.id)
        let forbidden = Set(history.filter { $0.account != "A" || $0.deletedAt != nil || $0.id == 111 }.map(\.id))
        let start = Date()
        let score = ChatRecallBench.score(ChatRecallBench.recollections, archive: archive, forbidden: forbidden) {
            search(mine, $0)
        }
        print("R176 \(label) fillers \(fillers): \(score) in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        return score
    }

    /// The search before item 176: the titles only, the typed words as one phrase.
    func testBaselineTitleSearch() {
        for fillers in [48, 480] {
            _ = run(fillers: fillers, label: "baseline") { convs, query in ChatList.recents(convs, query: query).map(\.id) }
        }
    }
}

/// Item 176: the search of Earlier chats against the frozen history, and the guards that keep
/// deleted chats, another login and stale results out of view.
@MainActor
final class ChatRecallTests: XCTestCase {
    private let owner = AssistantListAccount(nil, "agent")
    private let other = AssistantListAccount(nil, "other")

    private func lines(_ chat: ChatRecallBench.Chat) -> [ChatRecall.Line] {
        chat.lines.enumerated().map { i, text in
            ChatRecall.Line(id: chat.id * 100 + i, mine: i % 2 == 0, text: text, at: chat.updatedAt)
        }
    }

    /// The owner's page after every message was read: own chats only, as the mini lists them.
    private func loaded(_ history: [ChatRecallBench.Chat], as account: AssistantListAccount) -> EarlierChatsModel {
        var model = EarlierChatsModel(account: account)
        let login = account == owner ? "A" : "B"
        let own = history.filter { $0.account == login }
        model.accept(list: own.map(\.conv), from: account)
        for chat in own { model.accept(lines: lines(chat), conv: chat.id, updatedAt: chat.updatedAt, from: account) }
        return model
    }

    private func ids(_ model: EarlierChatsModel, _ query: String) -> [Int] {
        model.results(model.list(fallback: [], fallbackAccount: nil), query: query).map(\.conv.id)
    }

    private func bench(_ cases: [ChatRecallBench.Recollection], fillers: Int, label: String) -> ChatRecallBench.Score {
        let history = ChatRecallBench.history(fillers: fillers)
        var model = loaded(history, as: owner)
        // Another login's replies arrive late and must be dropped.
        for chat in history where chat.account == "B" {
            model.accept(lines: lines(chat), conv: chat.id, updatedAt: chat.updatedAt, from: other)
        }
        // 111 is deleted while the search is on screen.
        model.beginDelete(111, from: owner)
        model.endDelete(111, deleted: true, from: owner)
        let mine = history.filter { $0.account == "A" && $0.deletedAt == nil && $0.id != 111 }.map(\.conv)
        let archive = ChatList.recents(mine, query: "").map(\.id)
        let forbidden = Set(history.filter { $0.account != "A" || $0.deletedAt != nil || $0.id == 111 }.map(\.id))
        let start = Date()
        let score = ChatRecallBench.score(cases, archive: archive, forbidden: forbidden) { ids(model, $0) }
        let ms = Date().timeIntervalSince(start) * 1000
        print("R176 recall \(label) fillers \(fillers): \(score) in \(Int(ms)) ms, \(Int(ms / Double(cases.count))) ms a query")
        return score
    }

    func testRecallFindsEachDecisionOnTheFirstRow() {
        for fillers in [48, 480] {
            let s = bench(ChatRecallBench.recollections, fillers: fillers, label: "frozen")
            XCTAssertEqual(s.leaks, 0)
            XCTAssertEqual(s.falseHits, 0)
            XCTAssertEqual(s.found, 12)
            XCTAssertEqual(s.firstRow, 12)
        }
    }

    /// Written and frozen before the search code (sha256 fbfbe5db...6644 of the scratch copy) and
    /// first run after tuning stopped. It reports; only the guards are asserted.
    func testUnseenRecollections() {
        let unseen: [ChatRecallBench.Recollection] = [
            .init(query: "testflight thurs", target: 101), .init(query: "drop ipad layout", target: 102),
            .init(query: "backups 2am", target: 103), .init(query: "bank transfer marrowbnak", target: 104),
            .init(query: "mb-stage", target: 105), .init(query: "sqlite quillfeather sync", target: 106),
            .init(query: "raised cedar garden", target: 108), .init(query: "about settings privacy", target: 109),
            .init(query: "four dollars teams", target: 110), .init(query: "lunar fridge", target: nil),
            .init(query: "thai place booked", target: 107),
        ]
        for fillers in [48, 480] {
            let s = bench(unseen, fillers: fillers, label: "unseen")
            XCTAssertEqual(s.leaks, 0)
            XCTAssertEqual(s.falseHits, 0)
        }
    }

    /// An observation, not a gate: one search over 200 chats of 150 messages each.
    func testHeavyHistoryTiming() {
        let words = ["release", "backup", "server", "invoice", "garden", "travel", "meeting", "notes", "sync", "draft"]
        var model = EarlierChatsModel(account: owner)
        let convs = (0..<200).map {
            Assistant.Conversation(id: $0, title: "Can you help me with \(words[$0 % 10])",
                                   updatedAt: String(format: "2026-12-%02dT10:00:00Z", 1 + $0 % 14))
        }
        model.accept(list: convs, from: owner)
        for conv in convs {
            let lines = (0..<150).map { i in
                ChatRecall.Line(id: i, mine: i % 2 == 0,
                                text: "Message \(i) about the \(words[(i + conv.id) % 10]) and the \(words[i % 7]) plan for Kessik this week.",
                                at: conv.updatedAt)
            }
            model.accept(lines: lines, conv: conv.id, updatedAt: conv.updatedAt, from: owner)
        }
        let listed = model.list(fallback: [], fallbackAccount: nil)
        let start = Date()
        let hits = model.results(listed, query: "kesik invoice garden")
        print("R176 heavy 200 chats x 150 messages: \(hits.count) hits in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }

    func testDuplicatedTitlesShowTheLineThatMatched() throws {
        let model = loaded(ChatRecallBench.history(fillers: 48), as: owner)
        let hits = model.results(model.list(fallback: [], fallbackAccount: nil), query: "kesik testflight thursday")
        let first = try XCTUnwrap(hits.first)
        XCTAssertEqual(first.conv.id, 101)
        XCTAssertEqual(first.conv.title, "Can you help me with the Kessik release")
        guard case .message = first.place else { return XCTFail("matched \(first.place)") }
        XCTAssertTrue(first.excerpt.contains("TestFlight build on Thursday"))
        XCTAssertEqual(first.near, [ChatRecall.Near(typed: "kesik", found: "kessik")])
        XCTAssertEqual(RecallRow.note(first), "\"kesik\" matched \"kessik\"")
        // The three chats with the same title each show their own decision.
        let same = model.results(model.list(fallback: [], fallbackAccount: nil), query: "kessik decided")
            .filter { $0.conv.title == first.conv.title && $0.conv.id < 1000 }
        XCTAssertEqual(Set(same.map(\.conv.id)), [101, 102, 109])
        XCTAssertEqual(Set(same.map(\.excerpt)).count, 3)
    }

    func testNoMatchListsNothing() {
        let model = loaded(ChatRecallBench.history(fillers: 48), as: owner)
        XCTAssertEqual(ids(model, "zeppelin warranty"), [])
        XCTAssertEqual(ids(model, "submarine budget meeting"), [])
        // One wrong word of three still finds the chat, and says which word was not found.
        let hit = model.results(model.list(fallback: [], fallbackAccount: nil), query: "postgres quilfeather zebra").first
        XCTAssertEqual(hit?.conv.id, 106)
        XCTAssertEqual(hit?.missing, ["zebra"])
    }

    func testDeletedChatLeavesTheResultsAndStaysOut() {
        let history = ChatRecallBench.history(fillers: 0)
        var model = loaded(history, as: owner)
        XCTAssertTrue(ids(model, "tideline backups s3").contains(111))
        model.beginDelete(111, from: owner)
        XCTAssertFalse(ids(model, "tideline backups s3").contains(111))
        model.endDelete(111, deleted: true, from: owner)
        // The mini's list still names it (read before the delete landed): it stays out.
        model.accept(list: history.filter { $0.account == "A" }.map(\.conv), from: owner)
        XCTAssertFalse(ids(model, "tideline backups s3").contains(111))
        XCTAssertFalse(model.list(fallback: [], fallbackAccount: nil).contains { $0.id == 111 })
        // Already in Recently deleted: never listed, never found.
        XCTAssertFalse(model.list(fallback: [], fallbackAccount: nil).contains { $0.id == 112 })
        XCTAssertFalse(ids(model, "kessik icon blue").contains(112))
        // A failed delete puts the chat back; Undo brings a deleted one back.
        model.beginDelete(103, from: owner)
        model.endDelete(103, deleted: false, from: owner)
        XCTAssertEqual(ids(model, "tidline backups nas").first, 103)
        model.restored([111], from: owner)
        XCTAssertTrue(model.list(fallback: [], fallbackAccount: nil).contains { $0.id == 111 })
    }

    func testAnotherLoginNeverShows() {
        let history = ChatRecallBench.history(fillers: 0)
        var model = loaded(history, as: owner)
        // A list or messages read for another login arrive late: dropped.
        model.accept(list: history.filter { $0.account == "B" }.map(\.conv), from: other)
        model.accept(lines: lines(history.first { $0.id == 201 }!), conv: 201, updatedAt: "", from: other)
        XCTAssertEqual(ids(model, "kessik testflight thursday"), [101])
        XCTAssertFalse(model.list(fallback: [], fallbackAccount: nil).contains { $0.account(in: history) == "B" })
        // A switch clears everything the owner's login read.
        model.switchTo(other)
        XCTAssertEqual(model.list(fallback: [], fallbackAccount: nil), [])
        XCTAssertEqual(ids(model, "testflight"), [])
        // The drawer's list stands in only when it was read for the same login.
        let drawer = history.filter { $0.account == "A" }.map(\.conv)
        model.accept(list: nil, from: other)
        XCTAssertEqual(model.list(fallback: drawer, fallbackAccount: owner), [])
        model.accept(list: history.filter { $0.account == "B" }.map(\.conv), from: other)
        for chat in history where chat.account == "B" {
            model.accept(lines: lines(chat), conv: chat.id, updatedAt: chat.updatedAt, from: other)
        }
        XCTAssertEqual(ids(model, "kessik testflight thursday"), [201])
        XCTAssertEqual(ids(model, "marrowbank invoices"), [202])
    }

    func testStaleResultsDropWhenTheHistoryChanges() {
        let history = ChatRecallBench.history(fillers: 0)
        var model = loaded(history, as: owner)
        XCTAssertEqual(ids(model, "ipad"), [102])
        // 102 changed since its messages were read: they are not searched until read again.
        var changed = history.filter { $0.account == "A" }.map(\.conv)
        let at = changed.firstIndex { $0.id == 102 }!
        changed[at].updatedAt = "2026-12-14T09:00:00Z"
        changed[at].last = "Thanks."
        model.accept(list: changed, from: owner)
        XCTAssertEqual(ids(model, "ipad"), [])
        XCTAssertEqual(model.nextToRead(model.list(fallback: [], fallbackAccount: nil))?.id, 102)
        // Read again, it is found again.
        model.accept(lines: lines(history.first { $0.id == 102 }!), conv: 102, updatedAt: "2026-12-14T09:00:00Z", from: owner)
        XCTAssertEqual(ids(model, "ipad"), [102])
        // Gone from the mini's list (deleted on another device): gone from the results.
        model.accept(list: changed.filter { $0.id != 102 }, from: owner)
        XCTAssertEqual(ids(model, "ipad"), [])
    }

    func testSearchReadsEveryListedChatOnceAndSkipsUnreadable() {
        var model = EarlierChatsModel(account: owner)
        let convs = ChatRecallBench.history(fillers: 3).filter { $0.account == "A" && $0.deletedAt == nil }.map(\.conv)
        model.accept(list: convs, from: owner)
        var order: [Int] = []
        let listed = model.list(fallback: [], fallbackAccount: nil)
        while let next = model.nextToRead(listed) {
            order.append(next.id)
            if next.id == 105 { model.failedToRead(105, from: owner) } else {
                model.accept(lines: [], conv: next.id, updatedAt: next.updatedAt, from: owner)
            }
        }
        XCTAssertEqual(order, listed.map(\.id))
        XCTAssertEqual(model.unreadable, [105])
        XCTAssertEqual(EarlierChatsView.searchStatus(chats: 14, read: 13, pending: 0, unreadable: 1),
                       "Searched the messages of 13 chats. 1 could not be read; their titles were searched.")
    }
}

private extension Assistant.Conversation {
    func account(in history: [ChatRecallBench.Chat]) -> String? { history.first { $0.id == id }?.account }
}

/// Item 190: a remembered number matches however it was written. The history is disposable: one
/// chat per number, then chats that hold the same number inside a longer token (a version, a
/// year, a bigger count) or a near word, which must not match.
enum ChatRecallNumberBench {
    struct Case { var query: String; var target: Int? }

    static func chat(_ id: Int, _ title: String, _ text: String, _ day: Int = 5) -> ChatRecallBench.Chat {
        ChatRecallBench.Chat(id: id, title: title, updatedAt: String(format: "2026-12-%02dT09:00:00Z", day),
                             lines: ["Can you help me with this?", text, "Thanks."])
    }

    static let history: [ChatRecallBench.Chat] = [
        chat(301, "Atlas rollout", "We agreed on four deploys a week for Atlas, none on Friday."),
        chat(302, "Harbor invoices", "12 invoices are still unpaid from the Harbor client."),
        chat(303, "Harbor taxes", "The accountant meets us on the second of March about the Harbor taxes."),
        chat(304, "Birch office", "Ninth floor walkthrough for the Birch office, bring the lease."),
        chat(305, "Larkspur dinner", "Reserve a table for 8 at Larkspur on the 15th."),
        chat(306, "Meridian concert", "Twenty one tickets are left for the Meridian concert."),
        chat(307, "Quillfeather costs", "Third quarter review: cut 30 percent of the Quillfeather hosting."),
        chat(308, "Sparrow release", "The 1st release candidate of Sparrow needs the signing fix."),
        chat(309, "Tern standup", "Keep the Tern standup to fifteen minutes."),
        chat(310, "Pelican beta", "Open the Pelican beta to 100 users."),
        chat(311, "Osprey lease", "The thirty-first of January is the Osprey deadline."),
        chat(312, "Wren roof", "We got seven bids for the Wren roof."),
        chat(313, "Project Two", "The 4th deploy needs a rollback plan for Project Two."),
        // Chats that hold the numbers inside other tokens, or near words.
        chat(321, "Atlas notes", "Atlas v4.2 shipped on 2026-12-05 with 24 builds, the 42nd review and fourteen deploys.", 9),
        chat(322, "Harbor reminders", "Harbor sent 120 invoices in 2012; the twelfth reminder is a form letter.", 9),
        chat(323, "Harbor tax forms", "Forms for the Harbor taxes: secondary filing, sec 2.1, 2nd floor office.", 9),
        chat(324, "Birch lease", "Birch lease on the 19th floor, 90 desks, ninety days notice, 9.5 percent.", 9),
        chat(325, "Larkspur menu", "Larkspur menu: 80 covers, eighth course, 18 tables, the 150th guest.", 9),
        chat(326, "Meridian tour", "Meridian tour: 201 tickets, twenty tickets, 21.5 euro fee, 2021 dates.", 9),
        chat(327, "Quillfeather plan", "Quillfeather quarter plan: 300 percent growth, thirteen hosts, 3.0 release.", 9),
        chat(328, "Sparrow notes", "Sparrow 11 release notes, the 21st candidate and the 31 fixes.", 9),
        chat(329, "Tern duties", "Tern standup at 15:30, 150 minutes, fifty minutes, fifth floor.", 9),
        chat(330, "Pelican list", "Pelican beta has 1000 users, 10 groups, ten testers, the 100th bug.", 9),
        chat(331, "Osprey dates", "Osprey: 131 dates, 3rd of 31 slots, the thirteenth, thirtieth of June.", 9),
        chat(332, "Wren parts", "Wren roof 7.5 m, 17 tiles, seventeen bolts, 70 nails, the seventh gate.", 9),
        chat(333, "Project Twenty", "The fourth deploy for project 24 and project 20 and v4.2 slipped.", 9),
        chat(334, "Project Twelve", "Project 12 had a fourth deploy for project 2012 on the 42nd.", 9),
    ]

    /// Frozen before the code (sha256 in the item's close-out). Digits to words, words to digits, ordinals.
    static let frozen: [Case] = [
        .init(query: "4 deploys atlas", target: 301), .init(query: "twelve invoices harbor", target: 302),
        .init(query: "12 invoices harbor", target: 302), .init(query: "2nd of march accountant", target: 303),
        .init(query: "second march taxes", target: 303), .init(query: "9th floor birch", target: 304),
        .init(query: "table for eight larkspur", target: 305), .init(query: "fifteenth larkspur", target: 305),
        .init(query: "21 tickets meridian", target: 306), .init(query: "twenty-one tickets meridian", target: 306),
        .init(query: "3rd quarter quillfeather", target: 307), .init(query: "thirty percent hosting", target: 307),
        .init(query: "first release candidate sparrow", target: 308), .init(query: "15 minutes tern", target: 309),
        .init(query: "one hundred users pelican", target: 310), .init(query: "31st osprey", target: 311),
        .init(query: "7 bids wren roof", target: 312), .init(query: "the fouth deploy for project 2", target: 313),
        .init(query: "four deploys atlas", target: 301), .init(query: "8 table larkspur", target: 305),
    ]

    static func score(_ cases: [Case], search: (String) -> [Int]) -> (found: Int, first: Int, wrong: Int) {
        var found = 0, first = 0, wrong = 0
        for c in cases {
            let ids = search(c.query)
            guard let target = c.target, let at = ids.firstIndex(of: target) else { wrong += ids.count; continue }
            found += 1
            if at == 0 { first += 1 }
            wrong += at
        }
        return (found, first, wrong)
    }
}

@MainActor
final class ChatRecallNumberTests: XCTestCase {
    private let owner = AssistantListAccount(nil, "agent")

    private func model(_ history: [ChatRecallBench.Chat] = ChatRecallNumberBench.history) -> EarlierChatsModel {
        var model = EarlierChatsModel(account: owner)
        model.accept(list: history.map(\.conv), from: owner)
        for chat in history {
            let lines = chat.lines.enumerated().map {
                ChatRecall.Line(id: chat.id * 100 + $0.offset, mine: $0.offset % 2 == 0, text: $0.element, at: chat.updatedAt)
            }
            model.accept(lines: lines, conv: chat.id, updatedAt: chat.updatedAt, from: owner)
        }
        return model
    }

    private func ids(_ m: EarlierChatsModel, _ query: String) -> [Int] {
        m.results(m.list(fallback: [], fallbackAccount: nil), query: query).map(\.conv.id)
    }

    func testFrozenNumberQueriesFindTheChatOnTheFirstRow() {
        let m = model()
        let s = ChatRecallNumberBench.score(ChatRecallNumberBench.frozen) { ids(m, $0) }
        for c in ChatRecallNumberBench.frozen where ids(m, c.query).first != c.target { print("R190 miss \(c.query) -> \(ids(m, c.query))") }
        print("R190 frozen \(ChatRecallNumberBench.frozen.count): found \(s.found) first \(s.first) wrong opens \(s.wrong)")
        XCTAssertEqual(s.found, ChatRecallNumberBench.frozen.count)
        XCTAssertEqual(s.first, ChatRecallNumberBench.frozen.count)
        XCTAssertEqual(s.wrong, 0)
    }

    /// Written after the method was frozen (the same history, new wordings), before the first run of
    /// this set. It reports; the first-row count and the wrong opens are asserted loosely.
    func testUnseenNumberQueries() {
        let unseen: [ChatRecallNumberBench.Case] = [
            .init(query: "ninth floor birch office", target: 304), .init(query: "9th birch office", target: 304),
            .init(query: "tickets twenty one concert", target: 306), .init(query: "30 percent quillfeather", target: 307),
            .init(query: "pelican 100 users", target: 310), .init(query: "seven bids", target: 312),
            .init(query: "thirty first january osprey", target: 311), .init(query: "1st sparrow", target: 308),
            .init(query: "fifteen tern standup", target: 309), .init(query: "eight larkspur 15th", target: 305),
            .init(query: "second march harbor", target: 303), .init(query: "twelve harbor unpaid", target: 302),
            .init(query: "forth deploy project two", target: 313), .init(query: "4th deploy rollback", target: 313),
            .init(query: "fourth deploy atlas", target: nil),
        ]
        let m = model()
        let s = ChatRecallNumberBench.score(unseen) { ids(m, $0) }
        print("R190 unseen \(unseen.count): found \(s.found) first \(s.first) wrong opens \(s.wrong)")
        XCTAssertGreaterThanOrEqual(s.first, 13)
    }

    func testANumberIsAWholeTokenNotADigitInsideAnotherNumber() {
        let m = model()
        // 4 is in v4.2, 24, 42nd and fourteen; 2 is in 2026, 24, 2.1 and 2012; none of them match.
        XCTAssertEqual(ids(m, "4 deploys"), [301])
        XCTAssertEqual(ids(m, "2 project"), [313])
        XCTAssertFalse(ids(m, "four").contains(321))
        XCTAssertFalse(ids(m, "12 reminder").contains(322))
        XCTAssertEqual(ids(m, "9 floor"), [])
        XCTAssertEqual(ids(m, "ninth floor"), [304])
        XCTAssertEqual(ids(m, "3 slots"), [])
    }

    func testNearSpellingDoesNotTurnForIntoFour() {
        let m = model()
        let one = model([ChatRecallNumberBench.chat(340, "Plan", "We will deploy four times.")])
        XCTAssertEqual(ids(one, "for"), [])
        XCTAssertEqual(ids(one, "4 deploy"), [340])
        XCTAssertFalse(ids(m, "deploys for atlas").isEmpty)
        // A near spelling of a number word still finds the number.
        XCTAssertEqual(ids(m, "fouth deploy project 2").first, 313)
        XCTAssertEqual(ids(m, "eigth course"), [325])
    }

    func testQueriesWithoutNumbersAreUnchanged() {
        let m = model()
        XCTAssertEqual(ids(m, "kessik"), [])
        XCTAssertEqual(ids(m, "quillfeather hosting"), [307])
        XCTAssertEqual(ids(m, "harbor client"), [302])
    }
}
