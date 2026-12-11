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
        XCTAssertEqual(AgentRouter.resolve(id: "work", remote: false), .tab(.work))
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
        XCTAssertEqual(classes, ["open", "deny"])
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

    func testTheVerbIsAllowed() throws {
        XCTAssertTrue(AssistantRequest.verbs.contains("surface-set"))
        XCTAssertNoThrow(try AssistantRequest.line("surface-set", payload: ["hash": "00", "entries": []]))
    }
}
