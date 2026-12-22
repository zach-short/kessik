import SwiftUI
import UIKit
import XCTest
@testable import Kessik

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
        case .home: XCTAssertEqual(all, ["chat", "tasks"])
        case .kessik: XCTAssertEqual(all, ["chat", "sessions", "remote"])
        }
        XCTAssertEqual(ShellTab.start.rawValue, expected == .home ? "chat" : "sessions")
    }

    func testOnlyChatOffersMessageSending() {
        XCTAssertEqual(ShellTab.shellOwnsComposer, expected == .home)
        for tab in ShellTab.allCases {
            XCTAssertEqual(tab.showsComposer, tab == .chat, tab.rawValue)
        }
    }

    func testRemoteIsShownOnlyWhenItIsOn() {
        let off = ShellTab.visible(remote: false).map(\.rawValue)
        let on = ShellTab.visible(remote: true).map(\.rawValue)
        let placesOff = ShellPlace.visible(remote: false, assistant: true).map(\.rawValue)
        let placesOn = ShellPlace.visible(remote: true, assistant: true).map(\.rawValue)
        switch expected {
        case .home:
            XCTAssertEqual(off, on)
            XCTAssertFalse(on.contains("remote"))
            XCTAssertEqual(placesOff, ["drafts", "aboutMe", "health", "sessions", "digest"])
            XCTAssertEqual(placesOn, ["remote", "drafts", "aboutMe", "health", "sessions", "digest"])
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
        XCTAssertFalse(ShellTab.allCases.map(\.rawValue).contains("work"))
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
        XCTAssertFalse(places.contains("digest"))
        #if KESSIK_HOME
        XCTAssertTrue(places.contains("sessions"))
        #else
        XCTAssertTrue(places.contains("archived"))
        #endif
    }

    func testHomeIsChatFirstAndPublicKeepsItsSessionsTab() {
        let tabs = ShellTab.allCases.map(\.rawValue)
        #if KESSIK_HOME
        XCTAssertFalse(ShellChrome.sessionsButton)
        XCTAssertFalse(ShellChrome.macsButton)
        XCTAssertFalse(tabs.contains("sessions"))
        XCTAssertEqual(ShellPlace.sessions.title, "Sessions")
        XCTAssertEqual(ShellPlace.sessions.symbol, "terminal")
        XCTAssertEqual(ShellDestination.of(ShellPlace.sessions), .sheet(.sessions))
        XCTAssertTrue(ShellPlace.visible(remote: false, assistant: false).contains(.sessions))
        XCTAssertFalse(ShellPlace.allCases.map(\.rawValue).contains("archived"))
        #else
        XCTAssertTrue(tabs.contains("sessions"))
        XCTAssertEqual(ShellDestination.of(.sessions, remoteOn: false), .tab(.sessions))
        XCTAssertFalse(ShellPlace.allCases.map(\.rawValue).contains("sessions"))
        #endif
    }

    func testTheDrawerHoldsTheOldAssistantPlaces() {
        #if KESSIK_HOME
        let places = ShellPlace.visible(remote: true, assistant: true)
        XCTAssertEqual(places.map(\.title),
                       ["Remote", "Shadow drafts", "About me", "Server health", "Sessions", "Send digest"])
        XCTAssertFalse(places.map(\.rawValue).contains("jobs"))
        XCTAssertEqual(ShellDestination.of(ShellPlace.drafts), .sheet(.drafts))
        XCTAssertEqual(ShellDestination.of(ShellPlace.aboutMe), .sheet(.aboutMe))
        XCTAssertEqual(ShellDestination.of(ShellPlace.health), .sheet(.health))
        XCTAssertEqual(ShellDestination.of(ShellPlace.digest), .confirmDigest)
        XCTAssertEqual(places.filter { !$0.folded }, [.drafts, .aboutMe, .sessions])
        XCTAssertEqual(places.filter(\.folded), [.remote, .health, .digest])
        #else
        XCTAssertTrue(ShellPlace.allCases.allSatisfy { !$0.folded })
        #endif
    }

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
        XCTAssertEqual(ShellDestination.of(.remote, remoteOn: false), .sheet(.settings))
        XCTAssertEqual(ShellDestination.of(ShellPlace.archived), .tab(.sessions))
        XCTAssertEqual(ShellDestination.of(ShellPlace.macs), .sheet(.macs))
        XCTAssertEqual(ShellDestination.of(ShellPlace.guides), .sheet(.guides))
        #endif
    }

    func testShellRoutesOpenTodaysScreens() {
        #if KESSIK_HOME
        XCTAssertEqual(ShellRoute.statusButton, .capabilities)
        XCTAssertEqual(ShellRoute.statusButton.opens, .capabilities)
        XCTAssertEqual(ShellRoute.tasks, .tasksList)
        XCTAssertEqual(ShellRoute.sessionsButton, .sessionsSheet)
        XCTAssertEqual(ShellRoute.sessionsButton.opens, .sessions)
        XCTAssertEqual(ShellRoute.macsButton, .sessionsSheet)
        XCTAssertEqual(ShellRoute.macsButton.opens, .sessions)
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

    func testTheStatusButtonRouteResolvesToASheetInBothEditions() throws {
        let sheet = try XCTUnwrap(ShellRoute.statusButton.opens)
        XCTAssertFalse(sheet.detents.isEmpty)
        XCTAssertTrue(sheet.detents.contains(.large))
    }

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

    func testPageHeadersInSheetsDoNotUseTheLargeTitle() {
        XCTAssertTrue(PageHeaderTitle.large.showsTitle)
        XCTAssertTrue(PageHeaderTitle.inline.showsTitle)
        XCTAssertFalse(PageHeaderTitle.hidden.showsTitle)
        XCTAssertGreaterThan(PageHeaderTitle.inline.topPadding, PageHeaderTitle.large.topPadding)
    }

    func testTheConnectionCopy() {
        XCTAssertEqual(ShellStatusTone.online.spoken, "Connected to your Mac")
        XCTAssertEqual(ShellStatusTone.waitsForYou.spoken, "Needs you")
        XCTAssertEqual(ShellStatusTone.spoken(.needsLogin), "Your Mac needs a login")
        XCTAssertEqual(ShellStatusTone.spoken(.connected), "Connected to your Mac")
        XCTAssertEqual(ConnectionDetail.sentence(.connected), "Connected to your Mac")
    }

    func testOnlyTabsThatPushNeedAPushReport() {
        #if KESSIK_HOME
        XCTAssertTrue(ShellTab.chat.pushesPages)
        XCTAssertTrue(ShellTab.tasks.pushesPages)
        #else
        for tab in ShellTab.allCases { XCTAssertFalse(tab.pushesPages, tab.rawValue) }
        XCTAssertFalse(ShellChrome.sessionsButton)
        XCTAssertFalse(ShellChrome.macsButton)
        #endif
    }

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

    func testTheTopRoomIsNeverDoubled() {
        XCTAssertEqual(ShellTopInset.extra(edge: 116, stackSafeTop: 62), 54)
        XCTAssertEqual(ShellTopInset.extra(edge: 116, stackSafeTop: 116), 0)
        XCTAssertEqual(ShellTopInset.extra(edge: 116, stackSafeTop: 160), 0)
        XCTAssertEqual(ShellTopInset.extra(edge: 0, stackSafeTop: 62), 0)
    }
}
