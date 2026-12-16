import XCTest
@testable import Kessik

/// Item 108: the Siri and Shortcuts adapter exposes only class `open` and `change` entries of the
/// registry, generated from it, and a change goes through the card's own actions (Kessik Home).
@MainActor
final class AgentIntentsTests: XCTestCase {
    private func entry(_ id: String, _ safety: AgentSurfaceClass, kind: AgentSurfaceKind = .place,
                       params: [String: AgentSurfaceParam] = [:], target: AgentTarget? = .tab(.chat)) -> AgentSurfaceEntry {
        AgentSurfaceEntry(id: id, kind: kind, title: id, summary: "s", safety: safety, symbol: "circle",
                          path: "p", params: params, target: target)
    }

    // MARK: Class filter

    func testOnlyOpenAndChangeAreExposed() {
        XCTAssertEqual(AgentIntentCatalog.exposed, [.open, .change])
        for cls in [AgentSurfaceClass.act, .signed, .deny] {
            XCTAssertFalse(AgentIntentCatalog.exposed.contains(cls), "\(cls) must never be an intent")
        }
    }

    /// One synthetic entry of every class, as a place and as a setting: only open places and change
    /// settings come out.
    func testSyntheticEntriesOfEveryClass() {
        var entries: [AgentSurfaceEntry] = []
        for cls in AgentSurfaceClass.allCases {
            entries.append(entry("place.\(cls.rawValue)", cls))
            entries.append(entry("set.\(cls.rawValue)", cls, kind: .setting, params: ["value": .values(["a", "b"])], target: nil))
        }
        XCTAssertEqual(AgentIntentCatalog.places(in: entries).map(\.id), ["place.open"])
        XCTAssertEqual(AgentIntentCatalog.choices(in: entries).map(\.id), ["set.change=a", "set.change=b"])
    }

    /// The mutant that adds `act` to the exposed set fails the pin above, and an act entry stays out
    /// even when a caller passes the mutant set, because the router and the change check hold too.
    func testAnActEntryStaysOutEvenWithAMutantSet() {
        let entries = [entry("set.act", .act, kind: .setting, params: ["value": .values(["a"])], target: nil),
                       entry("place.act", .act)]
        let mutant = AgentIntentCatalog.exposed.union([.act])
        XCTAssertNotEqual(mutant, AgentIntentCatalog.exposed)
        XCTAssertTrue(AgentIntentCatalog.choices(in: entries, classes: mutant).isEmpty)
        XCTAssertTrue(AgentIntentCatalog.places(in: entries, classes: mutant).isEmpty)
    }

    /// The real registry: nothing of class deny, act or signed reaches an intent value.
    func testTheRegistryNeverLeaksAnotherClass() {
        let entries = AgentSurface.entries(remote: true)
        let exposedIDs = Set(AgentIntentCatalog.places(in: entries).map(\.id))
            .union(AgentIntentCatalog.choices(in: entries).map(\.settingID))
        XCTAssertFalse(exposedIDs.isEmpty)
        for id in exposedIDs {
            let cls = AgentSurface.entry(id)?.safety
            XCTAssertTrue(cls == .open || cls == .change, "\(id) is \(String(describing: cls))")
        }
        for denied in AgentSurface.all.filter({ $0.safety == .deny }) {
            XCTAssertFalse(exposedIDs.contains(denied.id), "\(denied.id) is deny")
        }
        // Security is a place to open, never a setting to change.
        XCTAssertTrue(exposedIDs.contains("settings.security"))
        XCTAssertFalse(exposedIDs.contains { $0.hasPrefix("security.") || $0.hasPrefix("approval.") })
    }

    // MARK: Mapping

    func testPlacesMatchTheRegistryAndNeedNoParameter() {
        let entries = AgentSurface.entries(remote: true)
        let places = AgentIntentCatalog.places(in: entries)
        let expected = entries.filter { $0.safety == .open && $0.params.isEmpty && $0.target != nil }.map(\.id)
        XCTAssertEqual(places.map(\.id), expected)
        XCTAssertFalse(places.contains { $0.id == "job.terminal" }, "it needs a job")
        let deleted = places.first { $0.id == "chat.deleted" }
        XCTAssertEqual(deleted?.title, "Recently deleted")
        XCTAssertTrue(deleted?.summary.contains("archived chats") == true, "Siri finds it by that phrase")
    }

    func testRemotePlaceFollowsTheSwitch() {
        XCTAssertTrue(AgentIntentCatalog.places(in: AgentSurface.entries(remote: true)).contains { $0.id == "remote" })
        XCTAssertFalse(AgentIntentCatalog.places(in: AgentSurface.entries(remote: false)).contains { $0.id == "remote" })
    }

    func testChoicesAreEverySettingValueTheCardAllows() {
        let entries = AgentSurface.entries(remote: false)
        let choices = AgentIntentCatalog.choices(in: entries)
        for setting in AppSetting.allCases {
            let mine = choices.filter { $0.settingID == setting.entryID }
            XCTAssertFalse(mine.isEmpty, setting.entryID)
            for choice in mine { XCTAssertTrue(setting.isValid(choice.value), "\(choice.id)") }
            switch setting.param {
            case .values(let values): XCTAssertEqual(mine.map(\.value), values)
            case .range(let low, let high): XCTAssertEqual(mine.count, high - low + 1)
            case .entity: XCTFail("a setting has no entity")
            }
        }
        XCTAssertEqual(AppSettingParam.name, AppSetting.paramName)
        let theme = choices.filter { $0.settingID == "appearance" }.map(\.value)
        XCTAssertEqual(theme, ["dark", "light", "system"])
    }

    func testChoiceIDsRoundTrip() {
        for choice in AgentIntentCatalog.choices(in: AgentSurface.entries(remote: true)) {
            let parts = AgentIntentCatalog.split(choice.id)
            XCTAssertEqual(parts?.setting, choice.settingID)
            XCTAssertEqual(parts?.value, choice.value)
        }
        XCTAssertNil(AgentIntentCatalog.split("appearance"))
    }

    // MARK: Same path as the card

    /// What the intent runs: the card's actions. Change writes through `AppSetting.write`, and Undo
    /// puts the old value back.
    func testChangeAndUndoUseTheCardActions() async throws {
        let defaults = UserDefaults(suiteName: "AgentIntentsTests.\(UUID().uuidString)")!
        let setting = AppSetting.appearance
        defaults.set("system", forKey: SettingsKey.appearance)
        let box = SettingSnapshotBox()
        let actions = SettingCardView.makeActions(setting: setting, new: "light", defaults: defaults,
                                                  shownOld: "system", box: box, changed: { _ in }, dismiss: {})
        XCTAssertEqual(setting.read(defaults), "system", "nothing is written before the primary runs")
        try await actions.primary.perform()
        XCTAssertEqual(setting.read(defaults), "light")
        try await actions.undo?.perform()
        XCTAssertEqual(setting.read(defaults), "system")
    }

    func testAValueOutsideTheAllowedSetWritesNothing() async {
        let defaults = UserDefaults(suiteName: "AgentIntentsTests.\(UUID().uuidString)")!
        let actions = SettingCardView.makeActions(setting: .appearance, new: "purple", defaults: defaults,
                                                  shownOld: "dark", box: SettingSnapshotBox(), changed: { _ in }, dismiss: {})
        do {
            try await actions.primary.perform()
            XCTFail("a bad value must throw")
        } catch {}
        XCTAssertEqual(AppSetting.appearance.read(defaults), "dark")
    }

    func testAnOpenIntentResolvesThroughTheRouterOnly() {
        XCTAssertNotNil(AgentRouter.resolve(id: "chat.deleted", remote: false))
        XCTAssertNil(AgentRouter.resolve(id: "security.face-id", remote: false), "deny never routes")
        XCTAssertNil(AgentRouter.resolve(id: "appearance", params: ["value": "light"], remote: false), "change is not a place")
    }

    func testTheInboxHandsOverOnce() {
        let inbox = AgentIntentInbox.shared
        inbox.pending = .newChat
        XCTAssertEqual(inbox.take(), .newChat)
        XCTAssertNil(inbox.pending, "cleared after use")
        XCTAssertNil(inbox.take(), "a second take finds nothing")
    }
}
