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
