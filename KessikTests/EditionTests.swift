import SwiftUI
import UIKit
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
            XCTAssertEqual(placesOff, ["drafts", "aboutMe", "health", "sessions"])
            XCTAssertEqual(placesOn, ["remote", "drafts", "aboutMe", "health", "sessions"])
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
        #if KESSIK_HOME
        XCTAssertTrue(places.contains("sessions"))
        #else
        XCTAssertTrue(places.contains("archived"))
        #endif
    }

    /// Kessik Home is chat-first (item 95): no round Sessions button, no Macs button, and a
    /// Sessions place in the drawer that opens the Sessions sheet. The public edition keeps its
    /// Sessions tab.
    func testHomeIsChatFirstAndPublicKeepsItsSessionsTab() {
        let tabs = ShellTab.allCases.map(\.rawValue)
        #if KESSIK_HOME
        XCTAssertFalse(ShellChrome.sessionsButton)
        XCTAssertFalse(ShellChrome.macsButton)
        XCTAssertFalse(tabs.contains("sessions"))
        XCTAssertEqual(ShellPlace.sessions.title, "Sessions")
        XCTAssertEqual(ShellPlace.sessions.symbol, "terminal")
        XCTAssertEqual(ShellDestination.of(ShellPlace.sessions), .sheet(.sessions))
        // It shows with the assistant off too, so sessions are always one level down.
        XCTAssertTrue(ShellPlace.visible(remote: false, assistant: false).contains(.sessions))
        // Archived sessions are inside the Sessions sheet, not a place of their own.
        XCTAssertFalse(ShellPlace.allCases.map(\.rawValue).contains("archived"))
        #else
        XCTAssertTrue(tabs.contains("sessions"))
        XCTAssertEqual(ShellDestination.of(.sessions, remoteOn: false), .tab(.sessions))
        XCTAssertFalse(ShellPlace.allCases.map(\.rawValue).contains("sessions"))
        #endif
    }

    /// Every old link (`showTab` in Guides, Remote and the Assistant) still lands on its place.
    func testOldRoutesStillOpenTheirPlaces() {
        XCTAssertEqual(ShellDestination.of(.settings, remoteOn: false), .sheet(.settings))
        #if KESSIK_HOME
        XCTAssertEqual(ShellDestination.of(.sessions, remoteOn: false), .sheet(.sessions))
        XCTAssertEqual(ShellDestination.of(.remote, remoteOn: true), .sheet(.remote))
        XCTAssertEqual(ShellDestination.of(.assistant, remoteOn: false), .tab(.chat))
        XCTAssertEqual(ShellDestination.of(ShellPlace.sessions), .sheet(.sessions))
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

    /// Item 84: the status button still opens a sheet in both editions, and that sheet has detents.
    func testTheStatusButtonRouteResolvesToASheetInBothEditions() throws {
        let sheet = try XCTUnwrap(ShellRoute.statusButton.opens)
        XCTAssertFalse(sheet.detents.isEmpty)
        XCTAssertTrue(sheet.detents.contains(.large))
    }

    /// Item 84, finding M1: the motion of a tab change shows exactly the selected tab and never
    /// picks a tab of its own. Reduce Motion keeps the scale at 1, so only the opacity changes.
    func testTheTabTransitionShowsOnlyTheSelectedTab() {
        for selected in ShellTab.allCases {
            let shown = ShellTab.allCases.filter { ShellTabMotion.opacity(selected: $0 == selected) == 1 }
            XCTAssertEqual(shown, [selected])
            for tab in ShellTab.allCases {
                XCTAssertEqual(ShellTabMotion.scale(selected: tab == selected, reduceMotion: true), 1)
                XCTAssertEqual(ShellTabMotion.scale(selected: tab == selected, reduceMotion: false),
                               tab == selected ? 1 : ShellTabMotion.hiddenScale)
            }
        }
        XCTAssertLessThan(ShellTabMotion.hiddenScale, 1)
    }

    /// Item 84, finding N8: the bar moves with the keyboard's own duration and curve.
    func testTheBarFollowsTheKeyboardMotion() {
        XCTAssertNil(KeyboardMotion.animation(duration: 0, curve: 7))
        XCTAssertNotNil(KeyboardMotion.animation(duration: 0.25, curve: 7))
        XCTAssertNotNil(KeyboardMotion.animation(duration: 0.25, curve: nil))
        let note = Notification(name: UIResponder.keyboardWillShowNotification, object: nil, userInfo: [
            UIResponder.keyboardAnimationDurationUserInfoKey: NSNumber(value: 0.25),
            UIResponder.keyboardAnimationCurveUserInfoKey: NSNumber(value: 7),
        ])
        XCTAssertNotNil(KeyboardMotion.animation(note))
        XCTAssertNil(KeyboardMotion.animation(Notification(name: UIResponder.keyboardWillHideNotification)))
    }

    /// Item 84, finding T6, and the owner's feedback of 2026-12-10: each sheet stops at its own
    /// heights, and every sheet shows the drag indicator, because a swipe down is the only close.
    func testEachSheetHasItsDetentsAndTheDragIndicator() {
        XCTAssertEqual(ShellSheet.sessions.detents, [.medium, .large])
        XCTAssertTrue(ShellSheet.sessions.allowsBackgroundInteraction)
        XCTAssertEqual(ShellSheet.connection.detents, [.height(320), .large])
        for sheet in [ShellSheet.settings, .macs, .guides, .remote] {
            XCTAssertEqual(sheet.detents, [.large], sheet.rawValue)
            XCTAssertFalse(sheet.allowsBackgroundInteraction, sheet.rawValue)
        }
        #if KESSIK_HOME
        XCTAssertEqual(ShellSheet.health.detents, [.height(320), .large])
        XCTAssertTrue(ShellSheet.drafts.shellOwnsNavigation)
        XCTAssertTrue(ShellSheet.aboutMe.shellOwnsNavigation)
        #endif
        for sheet in ShellSheet.allCases {
            XCTAssertEqual(sheet.dragIndicator, .visible, sheet.rawValue)
            XCTAssertFalse(sheet.detents.isEmpty, sheet.rawValue)
        }
    }

    /// Large titles are only for tab roots. A sheet header is smaller or leaves the title to the bar.
    func testPageHeadersInSheetsDoNotUseTheLargeTitle() {
        XCTAssertTrue(PageHeaderTitle.large.showsTitle)
        XCTAssertTrue(PageHeaderTitle.inline.showsTitle)
        XCTAssertFalse(PageHeaderTitle.hidden.showsTitle)
        // An inline header leaves room under the sheet's top edge, so nothing is cut off.
        XCTAssertGreaterThan(PageHeaderTitle.inline.topPadding, PageHeaderTitle.large.topPadding)
    }

    /// Item 84, findings C1 and C3: the connection copy.
    func testTheConnectionCopy() {
        XCTAssertEqual(ShellStatusTone.online.spoken, "Connected to your Mac")
        XCTAssertEqual(ShellStatusTone.waitsForYou.spoken, "Needs you")
        XCTAssertEqual(ShellStatusTone.spoken(.needsLogin), "Your Mac needs a login")
        XCTAssertEqual(ShellStatusTone.spoken(.connected), "Connected to your Mac")
        XCTAssertEqual(ConnectionDetail.sentence(.connected), "Connected to your Mac")
    }

    /// The drawer's edge swipe stays off on a tab that can push until the page says it is at its
    /// root, so the left edge keeps its swipe to go back.
    func testOnlyTabsThatPushNeedAPushReport() {
        #if KESSIK_HOME
        XCTAssertTrue(ShellTab.chat.pushesPages)
        XCTAssertTrue(ShellTab.work.pushesPages)
        XCTAssertFalse(ShellTab.tasks.pushesPages)
        #else
        for tab in ShellTab.allCases { XCTAssertFalse(tab.pushesPages, tab.rawValue) }
        XCTAssertFalse(ShellChrome.sessionsButton)
        XCTAssertFalse(ShellChrome.macsButton)
        #endif
    }

    /// Item 92 renamed the haptics toggle. No guide names the old label.
    func testGuidesUseTheCurrentHapticsLabel() {
        let text = Guide.all.flatMap(\.steps).map(\.text).joined(separator: " ")
        XCTAssertFalse(text.contains("Haptics on key taps"))
        XCTAssertTrue(text.contains("Settings > Terminal > Haptics sets"))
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

    /// Item 96: the system tab bar of iOS 26 shows exactly the edition's tabs. Kessik Home: Chat,
    /// Tasks and Work. The public edition: Chat and Sessions, and Remote only when it is on.
    func testTheSystemTabBarShowsTheEditionsTabs() {
        let off = ShellTab.visible(remote: false).map(\.rawValue)
        let on = ShellTab.visible(remote: true).map(\.rawValue)
        switch expected {
        case .home:
            XCTAssertEqual(off, ["chat", "tasks", "work"])
            XCTAssertEqual(on, ["chat", "tasks", "work"])
        case .kessik:
            XCTAssertEqual(off, ["chat", "sessions"])
            XCTAssertEqual(on, ["chat", "sessions", "remote"])
        }
    }

    /// Item 96: a tab picked in the system bar stays picked. The shell writes the pick through its
    /// binding, and a pick that is still a shown tab is kept as it is.
    @MainActor
    func testASelectionChangeKeepsTheSelectedTab() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("The system tab bar needs iOS 26.") }
        let tabs = ShellTab.visible(remote: true)
        var picked = ShellTab.start
        let selection = Binding(get: { picked }, set: { picked = $0 })
        let shell = SystemTabShell(tabs: tabs, selection: selection) { _ in
            EmptyView()
        } topBar: {
            EmptyView()
        } composer: {
            EmptyView()
        }
        UIHostingController(rootView: shell).loadViewIfNeeded()
        let pills = tabs.map { PillTab($0, label: $0.title, systemImage: $0.symbol) }
        for tab in tabs {
            shell.selection = tab
            XCTAssertEqual(picked, tab)
            XCTAssertEqual(PillTabBar<ShellTab, EmptyView>.resolve(picked, in: pills), tab)
        }
    }

    /// Item 96: the top room a page's navigation stack gets under the shell's round buttons. It
    /// is the part the stack's own safe area does not already hold, and never negative, so the
    /// gap is never doubled.
    func testTheTopRoomIsNeverDoubled() {
        XCTAssertEqual(ShellTopInset.extra(edge: 116, stackSafeTop: 62), 54)
        XCTAssertEqual(ShellTopInset.extra(edge: 116, stackSafeTop: 116), 0)
        XCTAssertEqual(ShellTopInset.extra(edge: 116, stackSafeTop: 160), 0)
        XCTAssertEqual(ShellTopInset.extra(edge: 0, stackSafeTop: 62), 0)
    }
}
