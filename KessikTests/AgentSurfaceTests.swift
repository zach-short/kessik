import XCTest
@testable import Kessik

/// The agent surface of item 105 (Kessik Home only): every case of every source type has an entry
/// or names the entry that covers it, the deny list is whole and never routes, the manifest keeps
/// the mini's own limits, and a reply's `surface` field draws a card only for an open place.
@MainActor
final class AgentSurfaceTests: XCTestCase {
    // MARK: Every case has an entry

    func testEveryCaseOfEverySourceHasAnEntryOrNamesOne() {
        let ids = Set(AgentSurface.all.map(\.id))
        for (name, source) in AgentSurface.sources {
            switch source {
            case .entry(let entry): XCTAssertFalse(entry.id.isEmpty, name)
            case .covered(let id): XCTAssertTrue(ids.contains(id), "\(name) names \(id), which has no entry")
            }
        }
        // The source list holds every case of each type (the switches make each case compile).
        let names = Set(AgentSurface.sources.map(\.name))
        for tab in ShellTab.allCases { XCTAssertTrue(names.contains("ShellTab.\(tab.rawValue)")) }
        for place in ShellPlace.allCases { XCTAssertTrue(names.contains("ShellPlace.\(place.rawValue)")) }
        for sheet in ShellSheet.allCases { XCTAssertTrue(names.contains("ShellSheet.\(sheet.rawValue)")) }
        for page in AssistantRoute.Page.allCases { XCTAssertTrue(names.contains("AssistantRoute.\(page.rawValue)")) }
        for page in SettingsPage.allCases { XCTAssertTrue(names.contains("SettingsPage.\(page.rawValue)")) }
        for flow in TabSetup.allCases { XCTAssertTrue(names.contains("TabSetup.\(flow.rawValue)")) }
        for guide in Guide.all { XCTAssertTrue(names.contains("Guide.\(guide.id)")) }
    }

    func testEveryPlaceOfTheDesignIsThere() {
        let ids = Set(AgentSurface.all.map(\.id))
        let places = ["chat", "chat.new", "chat.deleted", "tasks", "work", "jobs.archived", "drafts", "about-me",
                      "health", "remote", "sessions", "connection", "capabilities", "settings", "settings.macs",
                      "settings.appearance", "settings.keybar", "settings.snippets", "settings.tabs",
                      "settings.security", "settings.about", "settings.changelog", "guides", "setup.remote",
                      "setup.assistant", "setup.tailscale", "job.terminal"]
            + Guide.all.map { "guide.\($0.id)" }
        for id in places {
            XCTAssertTrue(ids.contains(id), "\(id) is missing")
            XCTAssertEqual(AgentSurface.entry(id)?.safety, .open, "\(id) is a place")
        }
    }

    func testTheSecurityPageOpensOnlyAndArchivedChatsMeanRecentlyDeleted() {
        XCTAssertEqual(AgentSurface.entry("settings.security")?.safety, .open)
        XCTAssertEqual(AgentRouter.resolve(id: "settings.security", remote: false), .settings([.security]))
        let deleted = AgentSurface.entry("chat.deleted")
        XCTAssertEqual(deleted?.title, "Recently deleted")
        XCTAssertTrue(deleted?.summary.contains("archived chats") == true, "the model maps archived chats here")
        XCTAssertEqual(AgentRouter.resolve(id: "chat.deleted", remote: false), .chatPage(.deleted))
    }

    // MARK: Deny

    /// The design's deny list (section 4.4). A refactor that drops one, or moves one out of deny,
    /// fails here, where a reviewer sees it.
    static let requiredDeny = [
        "security.face-id", "security.ssh-key", "security.passwords", "macs.edit", "macs.active", "macs.jump-host",
        "assistant.user", "assistant.tab", "capabilities.toggle", "approval.level", "approval.key", "approval.pin",
        "breaker", "privacy.taint", "privacy.sender-notes", "job.approve", "job.start", "draft.send", "chat.purge",
        "fact.delete", "fact.add", "session.type", "notifications.permission",
    ]

    func testTheDenyListIsWholeAndNeverRoutes() {
        for id in Self.requiredDeny {
            let entry = AgentSurface.entry(id)
            XCTAssertEqual(entry?.safety, .deny, "\(id) must be deny")
            XCTAssertNil(entry?.target, "\(id) has no target")
            XCTAssertNil(AgentRouter.resolve(id: id, remote: true), "\(id) must not route")
            XCTAssertNil(AppCard.make(.init(id: id), remote: true), "\(id) draws no card")
        }
        for entry in AgentSurface.all where entry.safety == .deny {
            XCTAssertNil(AgentRouter.resolve(id: entry.id, remote: true), "\(entry.id) must not route")
        }
    }

    func testADenyEntryDoesNotRouteEvenWithATargetSet() {
        var entry = AgentSurfaceEntry.denied("security.face-id", "Require Face ID", "Login security")
        entry.target = .settings([.security])
        XCTAssertNil(AgentRouter.resolve(id: entry.id, in: [entry]), "the class decides, not the target")
    }

    func testOnlyOpenEntriesRoute() {
        XCTAssertEqual(AgentSurface.entry("digest")?.safety, .act)
        XCTAssertNil(AgentRouter.resolve(id: "digest", remote: true), "an action has no place card")
        for entry in AgentSurface.all where entry.safety != .open {
            XCTAssertNil(AgentRouter.resolve(id: entry.id, remote: true), entry.id)
        }
    }

    // MARK: Routing

    func testEveryOpenEntryRoutes() {
        for entry in AgentSurface.entries(remote: true) where entry.safety == .open {
            let params = entry.params.mapValues { _ in "12" }
            XCTAssertNotNil(AgentRouter.resolve(id: entry.id, params: params, remote: true), entry.id)
        }
    }

    func testTargets() {
        XCTAssertEqual(AgentRouter.resolve(id: "work", remote: false), .tab(.tasks))
        XCTAssertEqual(AgentRouter.resolve(id: "drafts", remote: false), .place(.drafts))
        XCTAssertEqual(AgentRouter.resolve(id: "guides", remote: false), .sheet(.guides))
        XCTAssertEqual(AgentRouter.resolve(id: "guide.ssh-key", remote: false), .guide("ssh-key"))
        XCTAssertEqual(AgentRouter.resolve(id: "settings.keybar", remote: false), .settings([.appearance, .keybar]))
        XCTAssertEqual(AgentRouter.resolve(id: "settings.changelog", remote: false), .settings([.about, .changelog]))
        XCTAssertEqual(AgentRouter.resolve(id: "setup.tailscale", remote: false), .settings([.tabs], setup: .tailscale))
        XCTAssertEqual(AgentRouter.resolve(id: "chat.new", remote: false), .newChat)
        XCTAssertEqual(AgentRouter.resolve(id: "jobs.archived", remote: false), .archivedJobs)
    }

    func testRemoteRoutesOnlyWhileItsSwitchIsOn() {
        XCTAssertNil(AgentRouter.resolve(id: "remote", remote: false))
        XCTAssertEqual(AgentRouter.resolve(id: "remote", remote: true), .place(.remote))
    }

    func testUnknownIdsAndBadParametersDoNotRoute() {
        XCTAssertNil(AgentRouter.resolve(id: "settings.wallpaper", remote: true))
        XCTAssertNil(AgentRouter.resolve(id: "", remote: true))
        XCTAssertNil(AgentRouter.resolve(id: "work", params: ["job": "3"], remote: true), "an extra parameter")
        XCTAssertNil(AgentRouter.resolve(id: "job.terminal", remote: true), "a missing parameter")
        XCTAssertNil(AgentRouter.resolve(id: "job.terminal", params: ["job": "x"], remote: true))
        XCTAssertNil(AgentRouter.resolve(id: "job.terminal", params: ["job": "0"], remote: true))
        XCTAssertEqual(AgentRouter.resolve(id: "job.terminal", params: ["job": "12"], remote: true), .job(12))
    }

    func testSettingsPageChains() {
        XCTAssertEqual(SettingsPage.security.chain, [.security])
        XCTAssertEqual(SettingsPage.snippets.chain, [.appearance, .snippets])
        for page in SettingsPage.allCases {
            XCTAssertEqual(page.chain.last, page)
            XCTAssertNil(page.chain.first?.parent, "\(page) starts at the first list")
        }
    }

    // MARK: Manifest

    func testEveryEntryKeepsTheMinisLimits() {
        var seen = Set<String>()
        for entry in AgentSurface.all {
            XCTAssertTrue(AgentSurface.isValidID(entry.id), "id \(entry.id)")
            XCTAssertTrue(seen.insert(entry.id).inserted, "\(entry.id) repeats")
            XCTAssertFalse(entry.title.isEmpty, entry.id)
            XCTAssertLessThanOrEqual(entry.title.count, AgentSurface.titleLimit, entry.id)
            XCTAssertLessThanOrEqual(entry.summary.count, AgentSurface.summaryLimit, entry.id)
            XCTAssertTrue(AgentSurface.isPlain(entry.title), "title of \(entry.id)")
            XCTAssertTrue(AgentSurface.isPlain(entry.summary), "summary of \(entry.id)")
            XCTAssertLessThanOrEqual(entry.params.count, 8)
            for (name, param) in entry.params {
                XCTAssertNotNil(name.range(of: #"^[a-z][a-z0-9_]{0,23}$"#, options: .regularExpression))
                if case .entity(let kind) = param { XCTAssertTrue(["job", "chat"].contains(kind)) }
            }
        }
    }

    func testTheManifestHoldsOpenAndDenyEntriesAndAStableHash() throws {
        let manifest = AgentSurface.manifest(remote: false)
        XCTAssertEqual(manifest.hash.count, 64)
        XCTAssertNotNil(manifest.hash.range(of: #"^[0-9a-f]+$"#, options: .regularExpression))
        XCTAssertEqual(manifest.hash, AgentSurface.manifest(remote: false).hash)
        XCTAssertNotEqual(manifest.hash, AgentSurface.manifest(remote: true).hash, "the Remote switch changes the list")
        let classes = Set(manifest.entries.compactMap { $0["class"] as? String })
        XCTAssertEqual(classes, ["open", "change", "deny"], "item 106 publishes the setting entries")
        let ids = manifest.entries.compactMap { $0["id"] as? String }
        XCTAssertFalse(ids.contains("digest"), "an act entry waits for the row that draws its card")
        XCTAssertFalse(ids.contains("remote"))
        XCTAssertTrue(ids.contains("security.face-id"))
        XCTAssertLessThanOrEqual(ids.count, 300)
        for row in manifest.entries {
            XCTAssertTrue(Set(row.keys).isSubset(of: ["id", "kind", "title", "class", "summary", "params"]))
        }
        let terminal = try XCTUnwrap(manifest.entries.first { $0["id"] as? String == "job.terminal" })
        XCTAssertEqual((terminal["params"] as? [String: [String: String]])?["job"], ["entity": "job"])
        let line = try AssistantRequest.line("surface-set", payload: manifest.payload)
        XCTAssertTrue(line.hasPrefix("surface-set "))
        XCTAssertLessThan(line.count, 262_144)
    }

    func testPlainKeepsTheMinisCharacterSet() {
        XCTAssertEqual(AgentSurface.plain("Run `claude` in *Terminal*\nnow"), "Run claude in Terminal now")
        XCTAssertTrue(AgentSurface.isPlain("Owner\u{2019}s page: (A > B)"))
        XCTAssertFalse(AgentSurface.isPlain("a \"quote\""))
    }

    // MARK: The reply field

    private func message(_ json: String) throws -> Assistant.Message {
        try Assistant.decoder().decode(Assistant.Message.self, from: Data(json.utf8))
    }

    private let base = #""id": 9, "role": "assistant", "text": "Help is in Guides.", "card_id": null, "created_at": "2026-12-10T10:00:00-05:00""#

    func testASurfaceFieldDecodesAndNeverFailsTheMessage() throws {
        XCTAssertNil(try message("{\(base)}").proposal, "an old reply with no surface field")
        XCTAssertNil(try message("{\(base), \"surface\": null}").proposal)
        XCTAssertNil(try message("{\(base), \"surface\": \"guides\"}").proposal, "another shape is no card")
        XCTAssertNil(try message("{\(base), \"surface\": {\"params\": {}}}").proposal, "no id")
        XCTAssertNil(try message("{\(base), \"surface\": {\"id\": \"job.terminal\", \"params\": {\"job\": [1]}}}").proposal)
        let p = try XCTUnwrap(try message(#"{\#(base), "surface": {"id": "guides", "params": {}, "reason": "help is there"}}"#).proposal)
        XCTAssertEqual(p, .init(id: "guides", reason: "help is there"))
        let job = try XCTUnwrap(try message(#"{\#(base), "surface": {"id": "job.terminal", "params": {"job": 12}, "reason": null}}"#).proposal)
        XCTAssertEqual(job.params, ["job": "12"])
        let user = #"{"id": 9, "role": "user", "text": "x", "card_id": null, "created_at": "2026-12-10T10:00:00-05:00", "surface": {"id": "guides"}}"#
        XCTAssertNil(try message(user).proposal, "only an assistant message proposes")
    }

    func testCards() throws {
        let card = try XCTUnwrap(AppCard.make(.init(id: "settings.appearance", reason: "Theme is here"), remote: false))
        XCTAssertEqual(card.entry.title, "Appearance", "the title comes from the registry")
        XCTAssertEqual(card.path, "Settings > Appearance")
        XCTAssertEqual(card.reason, "Theme is here")
        XCTAssertEqual(try XCTUnwrap(AppCard.make(.init(id: "job.terminal", params: ["job": "12"]), remote: false)).path,
                       "Work > Job 12 > Terminal")
        XCTAssertNil(AppCard.make(.init(id: "remote"), remote: false), "an unavailable place draws nothing")
        XCTAssertNil(AppCard.make(.init(id: "weather"), remote: true))
    }

    func testAPlaceWithAShortListShowsTheListCard() throws {
        let jobs = try message(#"{\#(base), "surface": {"id": "work", "params": {}, "reason": null}}"#)
        XCTAssertEqual(jobs.cardKind, .jobs)
        let drafts = try message(#"{\#(base), "surface": {"id": "drafts", "params": {}, "reason": null}}"#)
        XCTAssertEqual(drafts.cardKind, .drafts)
        let guides = try message(#"{\#(base), "surface": {"id": "guides", "params": {}, "reason": null}}"#)
        XCTAssertNil(guides.cardKind, "a place with no list draws the place card")
        let both = try message(#"{\#(base), "view": "health", "surface": {"id": "work", "params": {}}}"#)
        XCTAssertEqual(both.cardKind, .health, "the view name of item 187 comes first")
    }

    func testAListCardNeedsTheRouterToo() throws {
        let wrong = try message(#"{\#(base), "surface": {"id": "work", "params": {"x": "1"}, "reason": null}}"#)
        XCTAssertNil(wrong.cardKind, "a wrong parameter draws no list card")
        for id in ["work", "drafts", "about-me", "health"] {
            XCTAssertNil(AppCardView.listKind(for: .init(id: id, params: ["job": "3"]), remote: true), id)
            XCTAssertNotNil(AppCardView.listKind(for: .init(id: id), remote: false), id)
        }
        let reasoned = try message(#"{\#(base), "surface": {"id": "drafts", "params": {}, "reason": "two wait for review"}}"#)
        XCTAssertEqual(reasoned.cardKind, .drafts)
        XCTAssertEqual(reasoned.proposal?.reason, "two wait for review", "the list card keeps the reason line")
    }

    func testASendWithAnotherHashResendsTheList() throws {
        let ours = AgentSurface.manifest(remote: false).hash
        XCTAssertFalse(ChatList.needsResend(held: ours, ours: ours))
        XCTAssertTrue(ChatList.needsResend(held: nil, ours: ours), "a reset mini holds none")
        XCTAssertTrue(ChatList.needsResend(held: "00000000", ours: ours))
        let sent = try Assistant.decoder().decode(AssistantReply.SentSurface.self, from: Data(
            #"{"conv": 3, "turn": 4, "message": 5, "queued_behind": false, "surface": null}"#.utf8))
        XCTAssertNil(sent.surface)
        let old = try Assistant.decoder().decode(AssistantReply.SentSurface.self, from: Data(
            #"{"conv": 3, "turn": 4, "message": 5, "queued_behind": false}"#.utf8))
        XCTAssertEqual(old.conv, 3, "a mini without the field still decodes")
    }

    // MARK: Settings (item 106)

    private func freshDefaults() -> UserDefaults {
        let name = "AgentSurfaceTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testEverySettingOfTheDesignHasAChangeEntry() throws {
        let ids = ["appearance", "haptics", "terminal.colors", "cursor", "cursor.blink", "text.size", "font", "tab.remote"]
        XCTAssertEqual(Set(AppSetting.allCases.map(\.entryID)), Set(ids))
        for id in ids {
            let entry = try XCTUnwrap(AgentSurface.entry(id), id)
            XCTAssertEqual(entry.safety, .change, id)
            XCTAssertEqual(entry.kind, .setting, id)
            XCTAssertEqual(Set(entry.params.keys), ["value"], id)
            XCTAssertNotNil(entry.target, "\(id) names its page for the already-set link")
        }
        XCTAssertEqual(AgentSurface.entry("appearance")?.params["value"], .values(["dark", "light", "system"]))
        XCTAssertEqual(AgentSurface.entry("text.size")?.params["value"], .range(9, 24))
        XCTAssertEqual(AgentSurface.entry("tab.remote")?.path, "Settings > Tabs")
        XCTAssertNil(AgentSurface.entry("assistant.tab")?.params["value"], "the Assistant switch stays deny")
        XCTAssertEqual(AgentSurface.entry("assistant.tab")?.safety, .deny)
    }

    func testTheManifestCarriesTheSettingsWithTheirValues() throws {
        let manifest = AgentSurface.manifest(remote: false)
        let row = try XCTUnwrap(manifest.entries.first { $0["id"] as? String == "appearance" })
        XCTAssertEqual(row["class"] as? String, "change")
        XCTAssertEqual((row["params"] as? [String: [String: [String]]])?["value"], ["values": ["dark", "light", "system"]])
        let size = try XCTUnwrap(manifest.entries.first { $0["id"] as? String == "text.size" })
        XCTAssertEqual((size["params"] as? [String: [String: Int]])?["value"], ["min": 9, "max": 24])
    }

    func testASettingProposalDrawsACardOnlyForAnAllowedValue() throws {
        let card = try XCTUnwrap(AppCard.make(.init(id: "appearance", params: ["value": "light"], reason: "you asked"), remote: false))
        XCTAssertEqual(card.change, SettingChange(setting: .appearance, new: "light"))
        XCTAssertNil(card.target)
        XCTAssertEqual(card.entry.title, "Theme", "the title comes from the registry")
        XCTAssertEqual(card.reason, "you asked")
        XCTAssertNil(AppCard.make(.init(id: "appearance", params: ["value": "purple"]), remote: false), "a value outside the set")
        XCTAssertNil(AppCard.make(.init(id: "appearance"), remote: false), "no value")
        XCTAssertNil(AppCard.make(.init(id: "appearance", params: ["value": "dark", "extra": "1"]), remote: false))
        XCTAssertNil(AppCard.make(.init(id: "text.size", params: ["value": "25"]), remote: false))
        XCTAssertNil(AppCard.make(.init(id: "text.size", params: ["value": "8"]), remote: false))
        XCTAssertNotNil(AppCard.make(.init(id: "text.size", params: ["value": "14"]), remote: false))
        XCTAssertNil(AppCard.make(.init(id: "font", params: ["value": "comic-sans"]), remote: false))
        XCTAssertNotNil(AppCard.make(.init(id: "font", params: ["value": "geist-mono"]), remote: false))
        XCTAssertNotNil(AppCard.make(.init(id: "tab.remote", params: ["value": "on"]), remote: false))
    }

    func testADenyEntryNeverDrawsASettingCard() {
        for id in Self.requiredDeny {
            XCTAssertNil(AppCard.make(.init(id: id, params: ["value": "off"]), remote: true), id)
        }
        XCTAssertNil(AppCard.make(.init(id: "assistant.tab", params: ["value": "off"]), remote: true))
    }

    func testReadAndWriteKeepTheSettingsControlsOwnStorage() {
        let d = freshDefaults()
        XCTAssertEqual(AppSetting.appearance.read(d), "dark", "the default")
        XCTAssertEqual(AppSetting.haptics.read(d), "on")
        XCTAssertEqual(AppSetting.cursorBlink.read(d), "on")
        XCTAssertEqual(AppSetting.remoteTab.read(d), "off")
        XCTAssertEqual(AppSetting.textSize.read(d), "13")
        XCTAssertEqual(AppSetting.terminalColors.read(d), "default")
        XCTAssertEqual(AppSetting.cursor.read(d), "block")
        XCTAssertEqual(AppSetting.font.read(d), "geist-mono")

        XCTAssertTrue(AppSetting.appearance.write("system", d))
        XCTAssertEqual(d.string(forKey: SettingsKey.appearance), "system")
        XCTAssertTrue(AppSetting.haptics.write("off", d))
        XCTAssertEqual(d.object(forKey: SettingsKey.hapticsEnabled) as? Bool, false)
        XCTAssertTrue(AppSetting.remoteTab.write("on", d))
        XCTAssertEqual(d.object(forKey: SettingsKey.remoteEnabled) as? Bool, true)
        XCTAssertTrue(AppSetting.textSize.write("16", d))
        XCTAssertEqual(d.double(forKey: SettingsKey.terminalFontSize), 16)
        XCTAssertEqual(AppSetting.textSize.read(d), "16")
        XCTAssertTrue(AppSetting.font.write("jetbrains-mono", d))
        XCTAssertEqual(d.string(forKey: SettingsKey.monoFont), "JetBrains Mono")
        XCTAssertEqual(AppSetting.font.read(d), "jetbrains-mono")
        XCTAssertTrue(AppSetting.terminalColors.write("tokyo-night", d))
        XCTAssertTrue(AppSetting.cursor.write("bar", d))
        XCTAssertEqual(d.string(forKey: SettingsKey.cursorShape), "bar")
    }

    func testAValueOutsideTheAllowedSetWritesNothing() {
        let d = freshDefaults()
        XCTAssertFalse(AppSetting.appearance.write("purple", d))
        XCTAssertFalse(AppSetting.textSize.write("99", d))
        XCTAssertFalse(AppSetting.textSize.write("big", d))
        XCTAssertFalse(AppSetting.font.write("Geist Mono", d), "the wire value is the slug")
        XCTAssertFalse(AppSetting.terminalColors.write("custom-1", d), "imported palettes stay out")
        XCTAssertNil(d.string(forKey: SettingsKey.appearance))
        XCTAssertNil(d.object(forKey: SettingsKey.terminalFontSize))
    }

    func testTheCardShowsOldAndNewValuesFromTheRegistry() {
        let change = SettingChange(setting: .appearance, new: "dark")
        XCTAssertEqual(change.line(old: "system"), "Theme: System > Dark")
        XCTAssertEqual(AppSetting.appearance.note(from: "system", to: "dark"), "System follows the phone; Dark stays dark.")
        XCTAssertNil(AppSetting.appearance.note(from: "light", to: "dark"))
        XCTAssertEqual(SettingChange(setting: .textSize, new: "14").line(old: "13"), "Text size: 13 pt > 14 pt")
        XCTAssertEqual(SettingChange(setting: .haptics, new: "off").line(old: "on"), "Haptics: On > Off")
        XCTAssertEqual(SettingChange(setting: .terminalColors, new: "solarized-dark").line(old: "default"),
                       "Terminal colors: Default > Solarized Dark")
    }

    func testTheSettingCardChangesOnTheTapAndUndoWritesTheOldValueOnce() async throws {
        let d = freshDefaults()
        d.set("light", forKey: SettingsKey.appearance)
        let model = ChatCardActionModel()
        var written: [String] = []
        let change = ChatCardAction(title: "Change", failureText: "no") {
            written.append("dark")
            AppSetting.appearance.write("dark", d)
        }
        let undo = ChatCardAction(title: "Undo", failureText: "no") {
            written.append("light")
            AppSetting.appearance.write("light", d)
        }
        XCTAssertEqual(AppSetting.appearance.read(d), "light", "nothing changes before the tap")
        model.undo(undo)
        await model.finish()
        XCTAssertTrue(written.isEmpty, "Undo does nothing before the change is done")
        model.tap(change)
        await model.finish()
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(AppSetting.appearance.read(d), "dark")
        model.undo(undo)
        model.undo(undo)
        await model.finish()
        XCTAssertTrue(model.undone)
        XCTAssertEqual(written, ["dark", "light"], "the old value is written once")
        XCTAssertEqual(AppSetting.appearance.read(d), "light")
    }

    /// Runs the real card actions against a store: Change, then Undo.
    private func run(_ setting: AppSetting, new: String, stored: Any?, key: String? = nil,
                     _ d: UserDefaults) async -> (model: ChatCardActionModel, actions: ChatCardActions) {
        if let stored { d.set(stored, forKey: setting.storageKey) }
        let actions = SettingCardView.makeActions(setting: setting, new: new, defaults: d,
                                                  shownOld: setting.read(d), box: SettingSnapshotBox(), changed: { _ in }, dismiss: {})
        let model = ChatCardActionModel()
        model.tap(actions.primary)
        await model.finish()
        return (model, actions)
    }

    func testTheRealCardActionsChangeThenUndoOnce() async throws {
        let d = freshDefaults()
        let (model, actions) = await run(.appearance, new: "dark", stored: "light", d)
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(d.string(forKey: SettingsKey.appearance), "dark")
        XCTAssertEqual(actions.doneLine, "Theme is Dark")
        let undo = try XCTUnwrap(actions.undo)
        model.undo(undo)
        model.undo(undo)
        await model.finish()
        XCTAssertTrue(model.undone)
        XCTAssertEqual(d.string(forKey: SettingsKey.appearance), "light", "Undo writes the old value, not the new")
    }

    func testUndoOfAnImportedPaletteAndFontRestoresTheRawValue() async throws {
        let d = freshDefaults()
        let (pm, pa) = await run(.terminalColors, new: "tokyo-night", stored: "custom-abc", d)
        pm.undo(try XCTUnwrap(pa.undo))
        await pm.finish()
        XCTAssertTrue(pm.undone)
        XCTAssertNil(pm.undoFailure)
        XCTAssertEqual(d.string(forKey: SettingsKey.terminalPalette), "custom-abc")
        let (fm, fa) = await run(.font, new: "menlo", stored: "My Imported Font", d)
        XCTAssertEqual(d.string(forKey: SettingsKey.monoFont), "Menlo")
        fm.undo(try XCTUnwrap(fa.undo))
        await fm.finish()
        XCTAssertEqual(d.string(forKey: SettingsKey.monoFont), "My Imported Font", "the family string, not the slug")
    }

    func testUndoOfAKeyThatWasNeverSetRemovesIt() async throws {
        let d = freshDefaults()
        let (model, actions) = await run(.haptics, new: "off", stored: nil, d)
        XCTAssertEqual(d.object(forKey: SettingsKey.hapticsEnabled) as? Bool, false)
        model.undo(try XCTUnwrap(actions.undo))
        await model.finish()
        XCTAssertNil(d.object(forKey: SettingsKey.hapticsEnabled))
        XCTAssertEqual(AppSetting.haptics.read(d), "on", "the default shows again")
    }

    func testARedrawBetweenChangeAndUndoKeepsTheSnapshot() async throws {
        let d = freshDefaults()
        d.set("light", forKey: SettingsKey.appearance)
        let box = SettingSnapshotBox()
        func build() -> ChatCardActions {
            SettingCardView.makeActions(setting: .appearance, new: "dark", defaults: d, shownOld: "light", box: box,
                                        changed: { _ in }, dismiss: {})
        }
        let first = build()
        let model = ChatCardActionModel()
        model.tap(first.primary)
        await model.finish()
        let second = build()
        model.undo(try XCTUnwrap(second.undo))
        await model.finish()
        XCTAssertTrue(model.undone)
        XCTAssertNil(model.undoFailure)
        XCTAssertEqual(d.string(forKey: SettingsKey.appearance), "light", "the exact old value")
    }

    func testUndoOfAStoredBoolAndAStoredNumber() async throws {
        let d = freshDefaults()
        let (bm, ba) = await run(.cursorBlink, new: "off", stored: false, d)
        XCTAssertEqual(d.object(forKey: SettingsKey.cursorBlink) as? Bool, false)
        d.set(true, forKey: SettingsKey.cursorBlink)
        let (bm2, ba2) = await run(.cursorBlink, new: "off", stored: true, d)
        XCTAssertEqual(AppSetting.cursorBlink.read(d), "off")
        bm2.undo(try XCTUnwrap(ba2.undo))
        await bm2.finish()
        XCTAssertEqual(d.object(forKey: SettingsKey.cursorBlink) as? Bool, true)
        _ = (bm, ba)
        let (nm, na) = await run(.textSize, new: "20", stored: 15.0, d)
        XCTAssertEqual(d.double(forKey: SettingsKey.terminalFontSize), 20)
        nm.undo(try XCTUnwrap(na.undo))
        await nm.finish()
        XCTAssertTrue(nm.undone)
        XCTAssertEqual(d.object(forKey: SettingsKey.terminalFontSize) as? Double, 15.0)
    }

    /// A store that ignores writes once frozen, so a restore does not hold.
    private final class FrozenDefaults: UserDefaults {
        var frozen = false
        override func set(_ value: Any?, forKey defaultName: String) {
            if !frozen { super.set(value, forKey: defaultName) }
        }
        override func removeObject(forKey defaultName: String) {
            if !frozen { super.removeObject(forKey: defaultName) }
        }
    }

    func testARestoreThatDoesNotHoldMakesUndoThrow() async throws {
        let name = "AgentSurfaceTests-frozen-\(UUID().uuidString)"
        let d = try XCTUnwrap(FrozenDefaults(suiteName: name))
        d.removePersistentDomain(forName: name)
        d.set("light", forKey: SettingsKey.appearance)
        let (model, actions) = await run(.appearance, new: "dark", stored: nil, d)
        XCTAssertEqual(model.phase, .done)
        d.frozen = true
        model.undo(try XCTUnwrap(actions.undo))
        await model.finish()
        XCTAssertFalse(model.undone)
        XCTAssertEqual(model.undoFailure, "Could not undo.")
        let unset = freshDefaults()
        XCTAssertTrue(AppSetting.appearance.restore(nil, unset))
    }

    func testUndoThatCannotRestoreThrowsSoTheFailureShows() async throws {
        let d = freshDefaults()
        let actions = SettingCardView.makeActions(setting: .appearance, new: "dark", defaults: d, shownOld: "light", box: SettingSnapshotBox(),
                                                  changed: { _ in }, dismiss: {})
        let model = ChatCardActionModel(phase: .done)
        model.undo(try XCTUnwrap(actions.undo))
        await model.finish()
        XCTAssertFalse(model.undone, "no Change ran, so nothing to restore")
        XCTAssertEqual(model.undoFailure, "Could not undo.")
    }

    func testAFailedUndoShowsItsSentenceAndMayRunAgain() async throws {
        struct Boom: Error {}
        let model = ChatCardActionModel()
        model.tap(ChatCardAction(title: "Change", failureText: "no") {})
        await model.finish()
        model.undo(ChatCardAction(title: "Undo", failureText: "Could not undo.") { throw Boom() })
        await model.finish()
        XCTAssertFalse(model.undone)
        XCTAssertEqual(model.undoFailure, "Could not undo.")
        model.undo(ChatCardAction(title: "Undo", failureText: "Could not undo.") {})
        await model.finish()
        XCTAssertTrue(model.undone)
        XCTAssertNil(model.undoFailure)
    }

    func testTheVerbIsAllowed() throws {
        XCTAssertTrue(AssistantRequest.verbs.contains("surface-set"))
        XCTAssertNoThrow(try AssistantRequest.line("surface-set", payload: ["hash": "00", "entries": []]))
    }

    // MARK: Item 133: a tainted topic draws no setting card

    private func proposalMessage(tainted: String?, id: String, value: String?) throws -> Assistant.Message {
        let flag = tainted.map { ", \"tainted\": \($0)" } ?? ""
        let params = value.map { "{\"value\": \"\($0)\"}" } ?? "{}"
        return try message("{\(base), \"surface\": {\"id\": \"\(id)\", \"params\": \(params)}\(flag)}")
    }

    func testATaintedMessageDrawsNoChangeCardButStillDrawsAnOpenCard() throws {
        let change = try proposalMessage(tainted: "true", id: "appearance", value: "dark")
        XCTAssertEqual(change.tainted, true)
        XCTAssertNil(change.appCard(remote: false), "a tainted topic never draws a setting card")
        let open = try proposalMessage(tainted: "true", id: "guides", value: nil)
        XCTAssertNotNil(open.appCard(remote: false), "an open card is unchanged")
    }

    func testAMissingTaintedFlagDrawsNoChangeCard() throws {
        let change = try proposalMessage(tainted: nil, id: "appearance", value: "dark")
        XCTAssertNil(change.tainted)
        XCTAssertNil(change.appCard(remote: false), "an older mini sends no flag")
        XCTAssertNotNil(try proposalMessage(tainted: nil, id: "guides", value: nil).appCard(remote: false))
    }

    func testAnUntaintedMessageDrawsTheChangeCard() throws {
        let change = try proposalMessage(tainted: "false", id: "appearance", value: "dark")
        XCTAssertEqual(change.appCard(remote: false)?.change, SettingChange(setting: .appearance, new: "dark"))
    }

    func testAPassedSettingCardHidesChange() {
        XCTAssertTrue(SettingCardView.isPassed(newerMessageExists: true, phase: .idle))
        XCTAssertFalse(SettingCardView.isPassed(newerMessageExists: false, phase: .idle))
        XCTAssertFalse(SettingCardView.isPassed(newerMessageExists: true, phase: .done), "a done change keeps its Undo")
        let actions = SettingCardView.makeActions(setting: .appearance, new: "dark", defaults: freshDefaults(),
                                                  shownOld: "light", box: SettingSnapshotBox(),
                                                  newerMessageExists: true, changed: { _ in }, dismiss: {})
        XCTAssertTrue(actions.isPassed)
        XCTAssertTrue(ChatCardRules.newerMessageExists(cardMessageID: 9, topicMessageIDs: [9, 10]))
    }
}
