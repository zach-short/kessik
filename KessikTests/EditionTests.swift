import XCTest
@testable import Kessik

/// The two editions (design 8.1). This file runs in both test bundles: KessikTests, hosted by the
/// public Kessik app, and KessikHomeTests, hosted by Kessik Home. The test bundle's own
/// `KESSIK_HOME` flag says which edition the host must be, so a host built with the wrong flag
/// fails here. scripts/check-public.sh does the other half: no personal words in the public build.
final class EditionTests: XCTestCase {
    #if KESSIK_HOME
    private let expected = Edition.home
    #else
    private let expected = Edition.kessik
    #endif

    func testTheHostIsTheExpectedEdition() {
        XCTAssertEqual(Edition.current, expected)
        XCTAssertEqual(Edition.current.hasAssistant, expected == .home)
    }

    func testEachEditionHasItsOwnTabs() {
        let all = ShellTab.allCases.map(\.rawValue)
        switch expected {
        case .home: XCTAssertEqual(all, ["chat", "tasks", "work"])
        case .kessik: XCTAssertEqual(all, ["chat", "sessions", "remote"])
        }
        // The public edition opens on Sessions, so a fresh install looks as it did before.
        XCTAssertEqual(ShellTab.start.rawValue, expected == .home ? "chat" : "sessions")
    }

    /// Kessik Home draws one chat box in the shell above the bar on every tab. The public edition
    /// draws its box inside the Chat page, so only on Chat.
    func testTheChatBoxShowsOnEveryTabInHomeAndOnlyOnChatInPublic() {
        XCTAssertEqual(ShellTab.shellOwnsComposer, expected == .home)
        for tab in ShellTab.allCases {
            switch expected {
            case .home: XCTAssertTrue(tab.showsComposer, tab.rawValue)
            case .kessik: XCTAssertEqual(tab.showsComposer, tab == .chat, tab.rawValue)
            }
        }
    }

    func testSendingFromAnyTabSelectsChat() {
        for tab in ShellTab.allCases { XCTAssertEqual(ShellTab.tabAfterSend(from: tab), .chat) }
    }

    func testRemoteIsShownOnlyWhenItIsOn() {
        let off = ShellTab.visible(remote: false).map(\.rawValue)
        let on = ShellTab.visible(remote: true).map(\.rawValue)
        let placesOff = ShellPlace.visible(remote: false, assistant: true).map(\.rawValue)
        let placesOn = ShellPlace.visible(remote: true, assistant: true).map(\.rawValue)
        switch expected {
        case .home:
            // Remote is in the drawer, not in the pill bar.
            XCTAssertEqual(off, on)
            XCTAssertFalse(on.contains("remote"))
            XCTAssertEqual(placesOff, ["drafts", "aboutMe", "health", "archived"])
            XCTAssertEqual(placesOn, ["remote", "drafts", "aboutMe", "health", "archived"])
        case .kessik:
            XCTAssertEqual(off, ["chat", "sessions"])
            XCTAssertEqual(on, ["chat", "sessions", "remote"])
            XCTAssertEqual(placesOn, ["macs", "archived", "guides"])
            XCTAssertEqual(placesOff, placesOn)
        }
    }

    func testTheAssistantIsAbsentFromThePublicEnums() {
        let isHome = expected == .home
        XCTAssertEqual(AppTab.allCases.map(\.rawValue).contains("assistant"), isHome)
        XCTAssertEqual(ShellTab.allCases.map(\.rawValue).contains("work"), isHome)
        XCTAssertEqual(ShellTab.allCases.map(\.rawValue).contains("tasks"), isHome)
        let places = ShellPlace.allCases.map(\.rawValue)
        for name in ["drafts", "aboutMe", "health"] {
            XCTAssertEqual(places.contains(name), isHome, name)
        }
    }

    func testTheAssistantSwitchHidesItsDrawerPlaces() {
        let places = ShellPlace.visible(remote: true, assistant: false).map(\.rawValue)
        XCTAssertFalse(places.contains("drafts"))
        XCTAssertFalse(places.contains("aboutMe"))
        XCTAssertFalse(places.contains("health"))
        XCTAssertTrue(places.contains("archived"))
    }

    /// Every old link (`showTab` in Guides, Remote and the Assistant) still lands on its place.
    func testOldRoutesStillOpenTheirPlaces() {
        XCTAssertEqual(ShellDestination.of(.settings, remoteOn: false), .sheet(.settings))
        #if KESSIK_HOME
        XCTAssertEqual(ShellDestination.of(.sessions, remoteOn: false), .sheet(.sessions))
        XCTAssertEqual(ShellDestination.of(.remote, remoteOn: true), .sheet(.remote))
        XCTAssertEqual(ShellDestination.of(.assistant, remoteOn: false), .tab(.chat))
        XCTAssertEqual(ShellDestination.of(ShellPlace.archived), .sheet(.sessions))
        XCTAssertEqual(ShellDestination.of(ShellPlace.remote), .sheet(.remote))
        #else
        XCTAssertEqual(ShellDestination.of(.sessions, remoteOn: false), .tab(.sessions))
        XCTAssertEqual(ShellDestination.of(.remote, remoteOn: true), .tab(.remote))
        // With Remote off there is no Remote tab; the link goes to the switch in Settings.
        XCTAssertEqual(ShellDestination.of(.remote, remoteOn: false), .sheet(.settings))
        XCTAssertEqual(ShellDestination.of(ShellPlace.archived), .tab(.sessions))
        XCTAssertEqual(ShellDestination.of(ShellPlace.macs), .sheet(.macs))
        XCTAssertEqual(ShellDestination.of(ShellPlace.guides), .sheet(.guides))
        #endif
    }

    /// The parts that later rows replace sit behind one route each (items 62, 66, 67 and 71),
    /// and each button route opens the sheet that the shell presents for it.
    func testShellRoutesOpenTodaysScreens() {
        #if KESSIK_HOME
        XCTAssertEqual(ShellRoute.statusButton, .capabilities)
        XCTAssertEqual(ShellRoute.statusButton.opens, .capabilities)
        XCTAssertEqual(ShellRoute.work, .jobsList)
        XCTAssertEqual(ShellRoute.tasks, .tasksNotice)
        XCTAssertEqual(ShellRoute.sessionsButton, .sessionsSheet)
        XCTAssertEqual(ShellRoute.sessionsButton.opens, .sessions)
        XCTAssertEqual(ShellRoute.macsButton, .sessionsSheet)
        // The Mac menu and the tab pages draw in place and open no sheet.
        XCTAssertEqual(ShellRoute.macsButton.opens, .sessions)
        XCTAssertNil(ShellRoute.work.opens)
        XCTAssertNil(ShellRoute.tasks.opens)
        #else
        XCTAssertEqual(ShellRoute.statusButton, .connectionDetail)
        XCTAssertEqual(ShellRoute.statusButton.opens, .connection)
        #endif
    }

    func testTheStatusButtonFollowsTheSharedConnectionState() {
        XCTAssertEqual(ShellStatusTone(.connected), .online)
        XCTAssertEqual(ShellStatusTone(.connecting), .waitsForYou)
        XCTAssertEqual(ShellStatusTone(.needsLogin), .waitsForYou)
        XCTAssertEqual(ShellStatusTone(.phoneOffline), .offline)
        XCTAssertEqual(ShellStatusTone(.macNotAnswering), .offline)
    }

    func testEachEditionHasItsOwnBundleIdAndName() throws {
        let id = try XCTUnwrap(Bundle.main.bundleIdentifier)
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        switch expected {
        case .kessik:
            XCTAssertFalse(id.hasSuffix(".home"), id)
            XCTAssertEqual(name, "Kessik")
        case .home:
            XCTAssertTrue(id.hasSuffix(".home"), id)
            XCTAssertEqual(name, "Kessik Home")
        }
    }
}
