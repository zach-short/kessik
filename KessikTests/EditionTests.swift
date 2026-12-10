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

    func testOnlyKessikHomeHasAnAssistantTab() {
        let all = AppTab.allCases.map(\.rawValue)
        XCTAssertEqual(all.contains("assistant"), expected == .home)
        // Even with the Settings switch on, the public edition shows no Assistant tab.
        let shown = AppTab.visible(assistant: true, remote: true).map(\.rawValue)
        XCTAssertEqual(shown.contains("assistant"), expected == .home)
        XCTAssertEqual(Array(shown.prefix(1)), ["sessions"])
        XCTAssertEqual(shown.last, "settings")
    }

    func testTheSwitchOffHidesTheAssistantInBothEditions() {
        let shown = AppTab.visible(assistant: false, remote: false).map(\.rawValue)
        XCTAssertEqual(shown, ["sessions", "settings"])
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
