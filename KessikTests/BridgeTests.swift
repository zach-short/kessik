import XCTest
import CryptoKit
import NIOSSH
@testable import Kessik

/// The bridge client: request lines, replies, the preferences export, and the signed approval
/// format of home-server item 105 (bridge/signature.py). Synthetic data only.
final class BridgeTests: XCTestCase {
    private let host = "0A1B2C3D-4E5F-6071-8293-A4B5C6D7E8F9"
    private let nonce = "AbCdEfGhIjKlMnOp_-0123456789"

    private func fact(_ id: Int, _ text: String) -> Assistant.Fact {
        Assistant.Fact(id: id, text: text, topic: "home", source: "manual", updatedAt: "2026-12-10T10:00:00-05:00")
    }

    private func unbase64url(_ text: String) -> Data? {
        var b64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b64 += String(repeating: "=", count: (4 - b64.count % 4) % 4)
        return Data(base64Encoded: b64)
    }

    // MARK: request lines and replies

    func testLineIsVerbWordThenBase64url() throws {
        XCTAssertEqual(try Bridge.line("status"), "status")
        XCTAssertEqual(try Bridge.line("breaker", "on"), "breaker on")
        let add = try Bridge.line("prefs-add", payload: ["text": "Likes tea; rm -rf ~ && echo $HOME"])
        let parts = add.split(separator: " ")
        XCTAssertEqual(parts.count, 2)
        XCTAssertEqual(parts[0], "prefs-add")
        XCTAssertNil(parts[1].rangeOfCharacter(from: CharacterSet(charactersIn: "+/=;&$ ")))
        let back = try JSONSerialization.jsonObject(with: XCTUnwrap(unbase64url(String(parts[1])))) as? [String: String]
        XCTAssertEqual(back?["text"], "Likes tea; rm -rf ~ && echo $HOME")
    }

    func testLineRejectsUnknownVerbsAndWords() {
        XCTAssertThrowsError(try Bridge.line("daemon"))
        XCTAssertThrowsError(try Bridge.line("start"))
        XCTAssertThrowsError(try Bridge.line("breaker", "off; true"))
    }

    func testCommandRunsTheInstalledBridgeAndKeepsARefusal() {
        XCTAssertEqual(Bridge.command("status"), #""$HOME"/Services/home-bridge/bin/bridge status || true"#)
    }

    func testDecodeReadsTheLastJSONLineAndHidesTheRawRefusal() throws {
        let ok = try Bridge.decode(Bridge.PreferenceID.self, from: "motd\n{\"ok\": true, \"id\": \"p4\"}\n")
        XCTAssertEqual(ok.id, "p4")
        let raw = #"{"ok": false, "error": "StateError: git push failed: /Users/someone/library"}"#
        XCTAssertThrowsError(try Bridge.decode(Bridge.PreferenceID.self, from: raw)) { error in
            XCTAssertEqual((error as? Bridge.Refused)?.detail, "StateError: git push failed: /Users/someone/library")
            XCTAssertFalse(error.localizedDescription.contains("/Users"))
            XCTAssertFalse(error.localizedDescription.contains("StateError"))
        }
        XCTAssertThrowsError(try Bridge.decode(Bridge.PreferenceID.self, from: "zsh: no such file or directory")) { error in
            XCTAssertTrue(error is Bridge.NotInstalled)
        }
        XCTAssertThrowsError(try Bridge.decode(Bridge.PreferenceID.self, from: "{not json")) { error in
            XCTAssertTrue(error is Bridge.NotInstalled)
        }
    }

    // MARK: the preferences export

    func testPreferencesExportParses() {
        XCTAssertEqual(Bridge.parsePreferences(#"[{"id": "p1", "text": "Prefers SwiftUI over UIKit"}]"#),
                       .list([Bridge.Preference(id: "p1", text: "Prefers SwiftUI over UIKit")]))
        XCTAssertEqual(Bridge.parsePreferences("[]\n"), .list([]))
    }

    func testPrefsListReplyDecodes() throws {
        let reply = """
        warning on stderr
        {"ok": true, "commit": "0123456789abcdef0123456789abcdef01234567", "items": [{"id": "p1", "text": "Prefers tea"}, {"id": "p4", "text": "Likes short answers"}]}
        """
        let list = try Bridge.decode(Bridge.PrefsList.self, from: reply)
        XCTAssertEqual(list.commit, "0123456789abcdef0123456789abcdef01234567")
        XCTAssertEqual(Bridge.checkedPreferences(list.items),
                       .list([Bridge.Preference(id: "p1", text: "Prefers tea"), Bridge.Preference(id: "p4", text: "Likes short answers")]))
        let empty = try Bridge.decode(Bridge.PrefsList.self, from: #"{"ok": true, "commit": "abc", "items": []}"#)
        XCTAssertEqual(Bridge.checkedPreferences(empty.items), .list([]))
    }

    func testPrefsDelLineCarriesTheExactIdAndText() throws {
        let pref = Bridge.Preference(id: "p7", text: "Likes tea; rm -rf ~ && echo $HOME")
        let line = try Bridge.prefsDelLine(pref)
        let parts = line.split(separator: " ", maxSplits: 1)
        XCTAssertEqual(parts.count, 2)
        XCTAssertEqual(parts[0], "prefs-del")
        let payload = String(parts[1])
        XCTAssertNil(payload.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=;&$ ")))
        XCTAssertEqual(payload.rangeOfCharacter(from: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_").inverted), nil)
        let data = try XCTUnwrap(unbase64url(payload))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"id":"p7","text":"Likes tea; rm -rf ~ && echo $HOME"}"#)
        XCTAssertThrowsError(try Bridge.prefsDelLine(Bridge.Preference(id: "x", text: "a")))
        XCTAssertThrowsError(try Bridge.prefsDelLine(Bridge.Preference(id: "p1", text: " padded ")))
    }

    func testSharedPreferencesFromReplyChecksTheList() throws {
        let good = #"{"ok": true, "commit": "abc", "items": [{"id": "p1", "text": "Prefers tea"}]}"#
        XCTAssertEqual(try Bridge.sharedPreferences(fromReply: good), .list([Bridge.Preference(id: "p1", text: "Prefers tea")]))
        let bad = #"{"ok": true, "commit": "abc", "items": [{"id": "p1", "text": "one"}, {"id": "p1", "text": "two"}]}"#
        XCTAssertEqual(try Bridge.sharedPreferences(fromReply: bad), .unreadable)
        XCTAssertThrowsError(try Bridge.sharedPreferences(fromReply: #"{"ok": false, "error": "no"}"#))
    }

    func testPrefsListRefusalAndBadReplyDoNotGiveAList() {
        XCTAssertThrowsError(try Bridge.decode(Bridge.PrefsList.self, from: #"{"ok": false, "error": "no clone"}"#))
        XCTAssertThrowsError(try Bridge.decode(Bridge.PrefsList.self, from: "not json"))
        XCTAssertThrowsError(try Bridge.decode(Bridge.PrefsList.self, from: #"{"ok": true, "commit": "abc"}"#))
        XCTAssertEqual(Bridge.checkedPreferences([Bridge.Preference(id: "p1", text: "a"), Bridge.Preference(id: "p1", text: "b")]), .unreadable)
        XCTAssertEqual(Bridge.checkedPreferences([Bridge.Preference(id: "p0", text: "a")]), .unreadable)
        XCTAssertEqual(Bridge.checkedPreferences([Bridge.Preference(id: "p1", text: "two\nlines")]), .unreadable)
        XCTAssertEqual(Bridge.command(Bridge.prefsListLine), #""$HOME"/Services/home-bridge/bin/bridge prefs-list || true"#)
    }

    func testAnythingButACleanListIsUnreadable() {
        XCTAssertEqual(Bridge.parsePreferences(#"{"unreadable": true}"#), .unreadable)
        XCTAssertEqual(Bridge.parsePreferences(""), .unreadable)
        XCTAssertEqual(Bridge.parsePreferences("[1, 2]"), .unreadable)
        XCTAssertEqual(Bridge.parsePreferences(#"[{"id": "p0", "text": "x"}]"#), .unreadable)
        XCTAssertEqual(Bridge.parsePreferences(#"[{"id": "p1", "text": "a"}, {"id": "p1", "text": "b"}]"#), .unreadable)
        XCTAssertEqual(Bridge.parsePreferences(#"[{"id": "p1", "text": "two\nlines"}]"#), .unreadable)
        XCTAssertEqual(Bridge.parsePreferences("[{\"id\": \"p1\", \"text\": \"\(String(repeating: "a", count: 201))\"}]"), .unreadable)
    }

    func testShareableTextFollowsTheBridgeRule() {
        XCTAssertEqual(Bridge.shareableText("  Prefers tea  \n"), "Prefers tea")
        XCTAssertEqual(Bridge.shareableText(String(repeating: "é", count: 200))?.unicodeScalars.count, 200)
        XCTAssertNil(Bridge.shareableText(String(repeating: "a", count: 201)))
        XCTAssertNil(Bridge.shareableText("   "))
        XCTAssertNil(Bridge.shareableText("one\ntwo"))
        XCTAssertNil(Bridge.shareableText("tab\there"))
        XCTAssertNil(Bridge.shareableText("no\u{00A0}break"))
        XCTAssertNil(Bridge.shareableText("zero\u{200B}width"))
    }

    func testFactsMatchTheirPreferenceByText() {
        let prefs = [Bridge.Preference(id: "p1", text: "Prefers tea"), Bridge.Preference(id: "p3", text: "Old line")]
        let facts = [fact(1, "Prefers tea "), fact(2, "Walks at 7 am")]
        XCTAssertEqual(Bridge.preference(for: facts[0], in: prefs)?.id, "p1")
        XCTAssertNil(Bridge.preference(for: facts[1], in: prefs))
        XCTAssertEqual(Bridge.unmatched(prefs, facts: facts), [Bridge.Preference(id: "p3", text: "Old line")])
    }

    // MARK: signed approvals

    func testLevelPicksTheKey() throws {
        // Item 56: level 3 asks for Face ID, so it signs with the biometric key.
        XCTAssertEqual(try Approval.use(for: "breaker-off", level: 3), .biometric)
        XCTAssertEqual(try Approval.use(for: "permission-allow", level: 3), .biometric)
        XCTAssertEqual(try Approval.use(for: "release", level: 3), .biometric)
        // A kind whose floor is 4 still picks the biometric key, at any level asked.
        XCTAssertEqual(try Approval.use(for: "release", level: 4), .biometric)
        XCTAssertEqual(try Approval.use(for: "send-message", level: 1), .biometric)
        XCTAssertThrowsError(try Approval.use(for: "rm-rf", level: 3))
        XCTAssertThrowsError(try Approval.use(for: "release", level: 5))
        XCTAssertThrowsError(try Approval.use(for: "release", level: 0))
    }

    /// Item 102: the phone makes, lists and pins only the biometric key. The tap use stays only to
    /// read an old pin line and to name the old Keychain item.
    func testOnlyTheBiometricKeyIsMade() {
        XCTAssertEqual(Approval.Use.made, [.biometric])
        XCTAssertEqual(Approval.Use(rawValue: "tap"), .tap)
        XCTAssertEqual(ApprovalKey.account(.tap), "approval-tap")
        XCTAssertEqual(ApprovalKey.account(.biometric), "approval-biometric")
    }

    /// Review N2: a call with the old tap use throws before a key is read, so no code path can sign
    /// without Face ID. The biometric use gets past the check (it then fails here only because the
    /// simulator has no Enclave key, with another reason).
    func testSignRefusesTheTapKey() async throws {
        XCTAssertThrowsError(try ApprovalKey.sign(.tap, Data("kessik".utf8), context: nil)) { error in
            XCTAssertEqual(error.localizedDescription, "Only the Face ID approval key signs. The tap key is retired.")
        }
        XCTAssertThrowsError(try ApprovalKey.requireBiometric(.tap))
        XCTAssertNoThrow(try ApprovalKey.requireBiometric(.biometric))
        do {
            _ = try await ApprovalKey.unlock(.tap, reason: "test")
            XCTFail("unlock gave a context for the tap key")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Only the Face ID approval key signs. The tap key is retired.")
        }
        XCTAssertThrowsError(try ApprovalKey.sign(.biometric, Data("kessik".utf8), context: nil)) { error in
            XCTAssertNotEqual(error.localizedDescription, "Only the Face ID approval key signs. The tap key is retired.")
        }
    }

    /// Item 102: the old tap key item is deleted on the first launch, once; the biometric key stays;
    /// to run the clean-up again is safe.
    func testRetireTapKeyDeletesOnlyTheTapItemOnce() throws {
        let suite = "BridgeTests.retire.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let keychain = Keychain(service: "BridgeTests.approval.\(UUID().uuidString)")
        defer {
            defaults.removePersistentDomain(forName: suite)
            keychain.deleteAll()
        }
        let tap = ApprovalKey.account(.tap), biometric = ApprovalKey.account(.biometric)
        try keychain.set(Data("old tap handle".utf8), for: tap)
        try keychain.set(Data("biometric handle".utf8), for: biometric)

        ApprovalKey.retireTapKey(keychain: keychain, defaults: defaults)
        XCTAssertNil(keychain.data(for: tap))
        XCTAssertEqual(keychain.data(for: biometric), Data("biometric handle".utf8))
        XCTAssertTrue(defaults.bool(forKey: ApprovalKey.tapRetiredKey))

        // Once: a later launch does not run it again.
        try keychain.set(Data("again".utf8), for: tap)
        ApprovalKey.retireTapKey(keychain: keychain, defaults: defaults)
        XCTAssertNotNil(keychain.data(for: tap))

        // Safe twice: with the mark gone, it runs again, and again with nothing to delete.
        defaults.removeObject(forKey: ApprovalKey.tapRetiredKey)
        ApprovalKey.retireTapKey(keychain: keychain, defaults: defaults)
        defaults.removeObject(forKey: ApprovalKey.tapRetiredKey)
        ApprovalKey.retireTapKey(keychain: keychain, defaults: defaults)
        XCTAssertNil(keychain.data(for: tap))
        XCTAssertEqual(keychain.data(for: biometric), Data("biometric handle".utf8))
    }

    /// Levels 1 and 2 are not signed as such: a signature always carries level 3 or more, as on the
    /// bridge. So no kind at any level reaches the tap key, and every approval asks for Face ID.
    func testEverySignatureAsksForFaceID() throws {
        for (kind, floor) in Approval.floors {
            for level in 1...4 {
                XCTAssertEqual(try Approval.signedLevel(for: kind, level: level), max(floor, level, 3), "\(kind) \(level)")
                XCTAssertEqual(try Approval.use(for: kind, level: level), .biometric, "\(kind) \(level)")
            }
        }
    }

    func testHostIDComesFromIoreg() {
        let out = "+-o J316sAP  <class IOPlatformExpertDevice>\n    {\n      \"IOPlatformUUID\" = \"\(host)\"\n    }\n"
        XCTAssertEqual(Approval.hostID(fromIoreg: out), host)
        XCTAssertNil(Approval.hostID(fromIoreg: out.lowercased()))
        XCTAssertNil(Approval.hostID(fromIoreg: "nothing"))
    }

    func testMessageIsTheExactSignedBytes() throws {
        let bytes = try Approval.message(host: host, kind: "breaker-off", target: "breaker", nonce: nonce, time: 1_765_400_000)
        XCTAssertEqual(String(decoding: bytes, as: UTF8.self),
                       "kessik-approval-v1\n\(host)\nbreaker-off\nbreaker\n\(nonce)\n1765400000\n")
        XCTAssertThrowsError(try Approval.message(host: host.lowercased(), kind: "breaker-off", target: "breaker", nonce: nonce, time: 1))
        XCTAssertThrowsError(try Approval.message(host: host, kind: "breaker-off", target: "a\nb", nonce: nonce, time: 1))
        XCTAssertThrowsError(try Approval.message(host: host, kind: "breaker-off", target: "breaker", nonce: "short", time: 1))
        XCTAssertThrowsError(try Approval.message(host: host, kind: "nope", target: "breaker", nonce: nonce, time: 1))
        XCTAssertThrowsError(try Approval.message(host: host, kind: "breaker-off", target: "breaker", nonce: nonce, time: 0))
    }

    func testNewNonceFitsTheBridgeRule() {
        let a = Approval.newNonce()
        XCTAssertNotNil(a.range(of: Approval.nonce, options: .regularExpression))
        XCTAssertNotEqual(a, Approval.newNonce())
    }

    func testLowSTurnsAHighSIntoNMinusS() throws {
        let key = P256.Signing.PrivateKey()
        let message = Data("kessik".utf8)
        for _ in 0..<16 {
            let raw = try key.signature(for: message).rawRepresentation
            let low = try Approval.lowS(raw)
            let s = [UInt8](low.suffix(32))
            XCTAssertFalse(Approval.halfOrder.lexicographicallyPrecedes(s))
            XCTAssertTrue(key.publicKey.isValidSignature(try P256.Signing.ECDSASignature(rawRepresentation: low), for: message))
            // The other form of the same signature comes back to the same low form.
            let high = Data(low.prefix(32)) + Data(subtract(Approval.order, s))
            XCTAssertTrue(Approval.halfOrder.lexicographicallyPrecedes([UInt8](high.suffix(32))))
            XCTAssertEqual(try Approval.lowS(high), low)
        }
        XCTAssertThrowsError(try Approval.lowS(Data(count: 63)))
    }

    func testKeyLineIsTheOpenSSHBlobWithItsUse() throws {
        let key = P256.Signing.PrivateKey()
        let line = Approval.keyLine(use: .biometric, x963: key.publicKey.x963Representation)
        let ssh = String(openSSHPublicKey: NIOSSHPrivateKey(p256Key: key).publicKey)
        XCTAssertEqual(line, "biometric \(ssh) kessik-approval")
        XCTAssertTrue(line.hasPrefix("biometric ecdsa-sha2-nistp256 AAAA"))
    }

    func testSignBuildsThePayloadTheBridgeReads() throws {
        let key = P256.Signing.PrivateKey()
        var used: Approval.Use?
        let payload = try Approval.sign(kind: "breaker-off", target: "breaker", level: 3, host: host, time: 1_765_400_000,
                                        nonce: nonce) { use, message in
            used = use
            return try key.signature(for: message).rawRepresentation
        }
        XCTAssertEqual(used, .biometric)
        XCTAssertEqual(Set(payload.keys), ["kind", "target", "nonce", "time", "sig"])
        XCTAssertEqual(payload["time"] as? Int, 1_765_400_000)
        let sig = try XCTUnwrap(payload["sig"] as? String)
        XCTAssertNotNil(sig.range(of: "^[A-Za-z0-9_-]{86}$", options: .regularExpression))
        let raw = try XCTUnwrap(unbase64url(sig))
        let message = try Approval.message(host: host, kind: "breaker-off", target: "breaker", nonce: nonce, time: 1_765_400_000)
        XCTAssertTrue(key.publicKey.isValidSignature(try P256.Signing.ECDSASignature(rawRepresentation: raw), for: message))
        XCTAssertNoThrow(try JSONSerialization.data(withJSONObject: payload))
    }

    /// A signature made by this code and checked by bridge/signature.py on the Mac (parse_keys,
    /// parse_payload, verify). The bytes here are that checked vector; the test proves the Swift side
    /// still builds the same message and key line for them, so a format change on either side fails.
    func testVectorCheckedByTheBridgeVerifier() throws {
        let line = Self.vector.line
        let fields = line.split(separator: " ")
        XCTAssertEqual(fields.count, 4)
        XCTAssertEqual(fields[0], "biometric")
        let blob = try XCTUnwrap(Data(base64Encoded: String(fields[2])))
        let point = blob.suffix(65)
        XCTAssertEqual(Approval.keyLine(use: .biometric, x963: Data(point)), line)
        let key = try P256.Signing.PublicKey(x963Representation: point)
        let message = try Approval.message(host: Self.vector.host, kind: "breaker-off", target: "breaker",
                                           nonce: Self.vector.nonce, time: Self.vector.time)
        let raw = try XCTUnwrap(unbase64url(Self.vector.sig))
        XCTAssertEqual(try Approval.lowS(raw), raw)
        XCTAssertTrue(key.isValidSignature(try P256.Signing.ECDSASignature(rawRepresentation: raw), for: message))
    }

    /// Writes signed payloads for the bridge verifier when TEST_RUNNER_BRIDGE_FIXTURE_OUT names a file
    /// (`xcodebuild test` passes it on as BRIDGE_FIXTURE_OUT). Skipped in the normal gate.
    func testWriteFixtureForTheBridgeVerifier() throws {
        guard let out = ProcessInfo.processInfo.environment["BRIDGE_FIXTURE_OUT"] else {
            throw XCTSkip("BRIDGE_FIXTURE_OUT is not set")
        }
        var cases: [[String: Any]] = []
        for i in 0..<24 {
            let key = P256.Signing.PrivateKey()
            let use = Approval.Use.biometric
            let kind = i % 2 == 0 ? "breaker-off" : "send-message"
            let target = i % 2 == 0 ? "breaker" : "job-\(i):msg"
            let payload = try Approval.sign(kind: kind, target: target, level: i % 2 == 0 ? 3 : 4, host: host,
                                            time: 1_765_400_000 + i) { _, message in
                try key.signature(for: message).rawRepresentation
            }
            cases.append(["line": Approval.keyLine(use: use, x963: key.publicKey.x963Representation), "use": use.rawValue,
                          "host": host, "payload": payload])
        }
        try JSONSerialization.data(withJSONObject: cases, options: [.sortedKeys]).write(to: URL(fileURLWithPath: out))
    }

    private static let vector = (
        line: "biometric ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBCeeltRFc91P9lpqte64plOPXcOzcoVbEMRPSw2xOb4xWJ0CYwIH3jVk8YEG/gVmy3fN4JWm0fSiPAAK8QCiU7w= kessik-approval",
        host: "0A1B2C3D-4E5F-6071-8293-A4B5C6D7E8F9",
        nonce: "CUtrojTejLLr43sVRipURsMf9mA-YhUm",
        time: 1_765_400_000,
        sig: "TyboT2ezgUs1uSnmBlJa9aDnOcOKbCcLJXYy-7G46-IZfNGTKzRLb1NGNDboC_haV7ACOC2s3vv-rq3h6qPyQQ"
    )

    func testHostPinPinsAtFirstUseAndRefusesAChangedID() throws {
        let suite = "BridgeTests.pin.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let pin = Approval.HostPin(defaults: defaults)
        let mac = UUID(), other = UUID()
        let changed = "0A1B2C3D-4E5F-6071-8293-A4B5C6D7E8F0"
        XCTAssertEqual(try pin.check(host, for: mac), host)
        XCTAssertEqual(pin.pinned(for: mac), host)
        XCTAssertEqual(try pin.check(host, for: mac), host)
        XCTAssertThrowsError(try pin.check(changed, for: mac)) { XCTAssertTrue($0 is Approval.HostPin.Changed) }
        XCTAssertEqual(pin.pinned(for: mac), host)
        XCTAssertEqual(pin.pending(for: mac), changed)
        XCTAssertThrowsError(try pin.check(changed, for: mac))
        // Another saved Mac has its own pin.
        XCTAssertEqual(try pin.check(changed, for: other), changed)
        // The person's tap trusts the new id.
        pin.trustPending(for: mac)
        XCTAssertNil(pin.pending(for: mac))
        XCTAssertEqual(try pin.check(changed, for: mac), changed)
        XCTAssertThrowsError(try pin.check(host, for: mac))
    }

    private func subtract(_ a: [UInt8], _ b: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: a.count)
        var borrow = 0
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            var d = Int(a[i]) - Int(b[i]) - borrow
            borrow = d < 0 ? 1 : 0
            if d < 0 { d += 256 }
            out[i] = UInt8(d)
        }
        return out
    }
}

/// The sharing rules of About me (FactSharing) against a fake bridge. Synthetic data only.
@MainActor
final class FactSharingTests: XCTestCase {
    struct Refused: Error {}

    final class FakeBridge: PreferenceBridge {
        var list: Bridge.Shared = .list([])
        var listFails = false
        var addFails = false
        var delFails = false
        var calls: [String] = []
        var deleted: [Bridge.Preference] = []

        func preferences() async throws -> Bridge.Shared {
            calls.append("list")
            if listFails { throw Refused() }
            return list
        }

        func share(_ text: String) async throws -> String {
            calls.append("add \(text)")
            if addFails { throw Refused() }
            return "p9"
        }

        func unshare(_ pref: Bridge.Preference) async throws {
            calls.append("del \(pref.id)")
            deleted.append(pref)
            if delFails { throw Refused() }
        }
    }

    private func fact(_ id: Int, _ text: String) -> Assistant.Fact {
        Assistant.Fact(id: id, text: text, topic: "home", source: "manual", updatedAt: "2026-12-10T10:00:00-05:00")
    }

    private func loaded(_ prefs: [Bridge.Preference]) async -> (FactSharing, FakeBridge) {
        let bridge = FakeBridge()
        bridge.list = .list(prefs)
        let sharing = FactSharing()
        sharing.describe = { _ in "Could not change the shared facts." }
        await sharing.load(via: bridge)
        bridge.calls = []
        return (sharing, bridge)
    }

    func testEditingNeverSharesTheNewText() async {
        let old = fact(1, "Prefers tea")
        let (sharing, bridge) = await loaded([Bridge.Preference(id: "p1", text: "Prefers tea")])
        await sharing.afterChange(old: old, newText: "Prefers green tea", remaining: [], via: bridge)
        XCTAssertEqual(bridge.calls, ["del p1"])
        XCTAssertEqual(bridge.deleted, [Bridge.Preference(id: "p1", text: "Prefers tea")])
        XCTAssertFalse(bridge.calls.contains { $0.hasPrefix("add") })
        XCTAssertEqual(sharing.prefs, [])
        // An unshared fact that is edited calls nothing.
        bridge.calls = []
        await sharing.afterChange(old: fact(2, "Walks at 7 am"), newText: "Walks at 8 am", remaining: [], via: bridge)
        XCTAssertEqual(bridge.calls, [])
        // Only spaces changed: the line stays shared.
        let (same, sameBridge) = await loaded([Bridge.Preference(id: "p1", text: "Prefers tea")])
        await same.afterChange(old: old, newText: " Prefers tea ", remaining: [], via: sameBridge)
        XCTAssertEqual(sameBridge.calls, [])
    }

    func testFailedUnshareKeepsTheSwitchOn() async throws {
        let shared = fact(1, "Prefers tea")
        let (sharing, bridge) = await loaded([Bridge.Preference(id: "p1", text: "Prefers tea")])
        bridge.delFails = true
        let pref = try XCTUnwrap(sharing.preference(for: shared))
        let worked = await sharing.unshare(pref, via: bridge)
        XCTAssertFalse(worked)
        XCTAssertEqual(bridge.calls, ["del p1", "list"])
        XCTAssertNotNil(sharing.preference(for: shared), "the switch reads the list again and stays on")
        XCTAssertEqual(sharing.message, "Could not change the shared facts.")
    }

    func testFailedShareReadsTheListAgainAndSendsNoSecondAdd() async {
        let tea = fact(1, "Prefers tea")
        let (sharing, bridge) = await loaded([])
        bridge.addFails = true
        // The add worked on the Mac, but its reply was lost.
        bridge.list = .list([Bridge.Preference(id: "p4", text: "Prefers tea")])
        await sharing.share(tea, via: bridge)
        XCTAssertEqual(bridge.calls, ["add Prefers tea", "list"])
        XCTAssertEqual(sharing.preference(for: tea)?.id, "p4", "the switch shows the truth")
        // A second tap does not add the line twice.
        await sharing.share(tea, via: bridge)
        XCTAssertEqual(bridge.calls, ["add Prefers tea", "list"])
        // While the list is unknown, nothing is shared.
        bridge.listFails = true
        await sharing.load(via: bridge)
        bridge.calls = []
        await sharing.share(fact(2, "Walks at 7 am"), via: bridge)
        XCTAssertEqual(bridge.calls, [])
    }

    func testFailedStaleUnshareKeepsItsMessageAfterALoad() async {
        let old = fact(1, "Prefers tea")
        let (sharing, bridge) = await loaded([Bridge.Preference(id: "p1", text: "Prefers tea")])
        bridge.delFails = true
        await sharing.afterChange(old: old, newText: nil, remaining: [], via: bridge)
        XCTAssertEqual(sharing.message, "Could not change the shared facts.")
        await sharing.load(via: bridge)
        XCTAssertEqual(sharing.message, "Could not change the shared facts.")
        // The next unshare that works clears it.
        bridge.delFails = false
        await sharing.unshare(Bridge.Preference(id: "p1", text: "Prefers tea"), via: bridge)
        XCTAssertNil(sharing.message)
    }

    func testUnknownListTellsThatTheOldLineMayStillBeShared() async {
        let bridge = FakeBridge()
        bridge.list = .unreadable
        let sharing = FactSharing()
        await sharing.load(via: bridge)
        XCTAssertNil(sharing.prefs)
        XCTAssertEqual(sharing.note, FactSharing.unreadable)
        bridge.calls = []
        await sharing.afterChange(old: fact(1, "Prefers tea"), newText: nil, remaining: [], via: bridge)
        XCTAssertEqual(sharing.message, FactSharing.mayStillBeShared)
        XCTAssertEqual(bridge.calls, [])
        // An edit that keeps the text says nothing.
        let quiet = FactSharing()
        await quiet.load(via: bridge)
        await quiet.afterChange(old: fact(1, "Prefers tea"), newText: "Prefers tea", remaining: [], via: bridge)
        XCTAssertNil(quiet.message)
    }

    func testAnotherFactWithTheSameTextKeepsTheLineShared() async {
        let (sharing, bridge) = await loaded([Bridge.Preference(id: "p1", text: "Prefers tea")])
        await sharing.afterChange(old: fact(1, "Prefers tea"), newText: nil, remaining: [fact(2, "Prefers tea")], via: bridge)
        XCTAssertEqual(bridge.calls, [])
    }
}

// MARK: - Item 195: the calls one Approve makes to start its job

/// Records every call a start makes and answers like the Mac. Synthetic paths and replies only.
@MainActor
private final class RecordedStartCalls: JobStartCalls {
    var calls: [String] = []
    var home = "/Users/owner"
    /// What `start-preview` and `start` answer. Nil: a good reply for the payload that came.
    var previewReply: String?
    var startReply: String?
    var badTarget = false
    /// Thrown by the `start` run, as MacLink's 20 s limit throws after the command was sent.
    var startError: Error?
    let signature: [String: Any] = ["v": 1, "kind": "start-freetext", "sig": "c2lnbmF0dXJl", "key": "approval-biometric"]

    func connect() async throws { calls.append("connect") }

    func run(_ command: String) async throws -> String {
        calls.append(command)
        if command == JobStart.reposCommand { return "\(home)\n\(JobStartCallTests.path)\n" }
        if command == JobGitCheck.clockCommand { return "1765900000\n" }
        if command.hasPrefix(Bridge.program + " start-preview ") {
            if let previewReply { return previewReply }
            let p = try JobStartCallTests.payload(command, verb: "start-preview")
            let base = String(repeating: "a", count: 40), home = String(repeating: "b", count: 40)
            let target = badTarget ? "start:41:" + String(repeating: "0", count: 64) : Bridge.startTarget(
                card: p["card"] as! Int, repo: p["repo"] as! String, path: p["path"] as! String, model: p["model"] as! String,
                effort: p["effort"] as! String, base: base, claudeHome: home, task: p["task"] as! String)
            return #"{"ok": true, "card": 41, "base": "\#(base)", "claude_home": "\#(home)", "level": 2, "target": "\#(target)"}"#
        }
        if command.hasPrefix(Bridge.program + " start ") {
            if let startError { throw startError }
            return startReply ?? #"{"ok": true, "job": 41, "session": "job-41", "clone": "/Users/owner/Developer/sandbox/jobs/job-41", "branch": "job/41", "base": "aaaa", "level": 2, "state": "started"}"#
        }
        if command.contains(Tmux.startedMarker) { return Tmux.startedMarker + "\n" }
        return ""
    }

    func sign(target: String, level: Int, job: Int) async throws -> [String: Any] {
        calls.append("sign \(target) \(level) \(job)")
        return signature
    }
}

@MainActor
final class JobStartCallTests: XCTestCase {
    static let home = "/Users/owner"
    static let path = "/Users/owner/Developer/acme/widget"
    static let clone = "/Users/owner/Developer/sandbox/jobs/job-41"
    static let job = Assistant.JobSpec(id: 41, session: "job-41", repo: "widget", path: path, tier: "Default",
                                       model: "opus", task: "Fix the broken link in the README.")
    /// Measured on main (12a692b + this test only, 2026-12-16): the SHA-256 of the admin login commands main's
    /// `ChatView.start` builds for `job` with no home folder known yet: the repo list, the tmux start, the clock.
    static let mainTranscript = "c628aba00d5e9bafcf4e3f54480d981351e079eb7c2b57faf313e4222f5e8762"

    static func payload(_ command: String, verb: String) throws -> [String: Any] {
        let prefix = Bridge.program + " \(verb) ", suffix = " || true"
        guard command.hasPrefix(prefix), command.hasSuffix(suffix) else { throw Bridge.BadArgument() }
        var b64 = String(command.dropFirst(prefix.count).dropLast(suffix.count))
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b64 += String(repeating: "=", count: (4 - b64.count % 4) % 4)
        let data = try XCTUnwrap(Data(base64Encoded: b64))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func launch(_ calls: RecordedStartCalls, bridge: Bool, home: String? = "/Users/owner", checks: JobGitCheck? = nil,
                        current: @escaping () -> Bool = { true }) async throws -> JobStart.Launched {
        try await JobStart.launch(Self.job, throughBridge: bridge, home: home, testDigest: nil, calls: calls,
                                  checks: checks, current: current, learned: { _ in })
    }

    private func gitChecks() throws -> JobGitCheck {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "item195-\(UUID().uuidString)"))
        var mac = Host(name: "Mac", hostname: "example.invalid", username: "owner")
        mac.id = UUID()
        let checks = JobGitCheck(mac: mac, user: "agent", defaults: defaults)
        checks.takeSnapshot([])
        return checks
    }

    private func ended(_ id: Int, status: String = "finished") -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: "widget", path: Self.path, tier: "Default", model: "opus",
                      task: "Fix it", status: status, lastEvent: "stop", updatedAt: "2026-12-16T09:00:00Z", archivedAt: nil)
    }

    override func setUp() {
        super.setUp()
        JobStart.remember(repos: [Self.path], home: Self.home)
    }

    // The setting off: the same calls as main, byte for byte.

    func testOffMakesMainsCalls() async throws {
        let calls = RecordedStartCalls()
        var learned: String?
        let launched = try await JobStart.launch(Self.job, throughBridge: false, home: nil, testDigest: nil, calls: calls,
                                                 checks: nil, current: { true }, learned: { learned = $0 })
        XCTAssertEqual(calls.calls.first, "connect")
        let transcript = calls.calls.dropFirst().joined(separator: "\n--\n")
        let digest = SHA256.hash(data: Data(transcript.utf8)).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(digest, Self.mainTranscript, "the tmux path must make main's calls")
        XCTAssertEqual(calls.calls.count, 4)
        XCTAssertFalse(calls.calls.contains { $0.contains("home-bridge") || $0.hasPrefix("sign") })
        XCTAssertEqual(learned, Self.home)
        XCTAssertEqual(launched, JobStart.Launched(session: "job-41", folder: Self.path, clone: nil, needsTrust: false,
                                                   clock: "1765900000\n"))
    }

    // The setting on: start-preview, the signature, a signed start, the clock, and nothing else.

    func testOnMakesExactlyPreviewThenASignedStartForThatCard() async throws {
        let calls = RecordedStartCalls()
        let launched = try await launch(calls, bridge: true)
        XCTAssertEqual(calls.calls.count, 5, "\(calls.calls)")
        XCTAssertEqual(calls.calls[0], "connect")
        let preview = try Self.payload(calls.calls[1], verb: "start-preview")
        XCTAssertEqual(Set(preview.keys), ["card", "repo", "path", "model", "effort", "task"])
        XCTAssertEqual(preview["card"] as? Int, 41)
        XCTAssertEqual(preview["path"] as? String, Self.path)
        XCTAssertEqual(preview["repo"] as? String, "widget")
        XCTAssertEqual(preview["model"] as? String, "opus")
        XCTAssertEqual(preview["effort"] as? String, Bridge.jobEffort)
        XCTAssertEqual(preview["task"] as? String, Self.job.task)
        let target = Bridge.startTarget(card: 41, repo: "widget", path: Self.path, model: "opus", effort: Bridge.jobEffort,
                                        base: String(repeating: "a", count: 40), claudeHome: String(repeating: "b", count: 40),
                                        task: Self.job.task)
        XCTAssertEqual(calls.calls[2], "sign \(target) 2 41", "the app signs the target it computed, at the preview's level")
        var start = try Self.payload(calls.calls[3], verb: "start")
        let approval = try XCTUnwrap(start.removeValue(forKey: "approval") as? [String: Any])
        XCTAssertEqual(NSDictionary(dictionary: approval), NSDictionary(dictionary: calls.signature), "the start is signed")
        XCTAssertEqual(NSDictionary(dictionary: start), NSDictionary(dictionary: preview), "the start is the previewed payload")
        XCTAssertEqual(calls.calls[4], JobGitCheck.clockCommand)
        XCTAssertFalse(calls.calls.contains { $0.contains("tmux") || $0 == JobStart.reposCommand })
        XCTAssertEqual(launched, JobStart.Launched(session: "job-41", folder: Self.clone, clone: Self.clone,
                                                   needsTrust: false, clock: "1765900000\n"))
    }

    func testOnFollowsTheTrustStateTheBridgeReturns() async throws {
        let calls = RecordedStartCalls()
        calls.startReply = #"{"ok": true, "job": 41, "session": "job-41", "clone": "\#(Self.clone)", "branch": "job/41", "state": "needs-trust"}"#
        let launched = try await launch(calls, bridge: true)
        XCTAssertTrue(launched.needsTrust)
        XCTAssertEqual(launched.clone, Self.clone)
    }

    // A refusal: the bridge's reason, and nothing started anywhere else.

    func testARefusalShowsTheBridgesReasonAndStartsNothing() async throws {
        let refusals = [
            ("start", "Refused: the breaker is on (the owner turned it on)", "the breaker is on"),
            ("start", "Refused: free disk is 6.2 GB, below 10 GB", "free disk is 6.2 GB, below 10 GB"),
            ("start", "Refused: the signature does not verify with any approval key", "the signature does not verify"),
            ("start", "Refused: the job did not start: needs-trust for /Users/owner/Developer/sandbox/jobs/job-41",
             "the job did not start: needs-trust for ~/Developer/sandbox/jobs/job-41"),
            ("start-preview", "Refused: the path must be inside ~/Developer", "the path must be inside ~/Developer"),
        ]
        for (verb, error, reason) in refusals {
            let calls = RecordedStartCalls()
            let reply = #"{"ok": false, "error": "\#(error)"}"#
            if verb == "start" { calls.startReply = reply } else { calls.previewReply = reply }
            do {
                _ = try await launch(calls, bridge: true)
                XCTFail("\(error) must throw")
            } catch {
                XCTAssertTrue(error is JobStart.Rejected, "\(error)")
                XCTAssertTrue(error.localizedDescription.contains("the bridge refused: " + reason), error.localizedDescription)
                XCTAssertLessThanOrEqual(error.localizedDescription.count, 200, "the card note keeps all of it")
            }
            XCTAssertFalse(calls.calls.contains { $0.contains("tmux") || $0.contains(Tmux.startedMarker) },
                           "no fallback to the tmux start: \(calls.calls)")
            XCTAssertFalse(calls.calls.contains(JobGitCheck.clockCommand))
            XCTAssertEqual(calls.calls.filter { $0.hasPrefix("sign") }.count, verb == "start" ? 1 : 0)
        }
    }

    func testAPreviewThatDoesNotMatchIsNeverSignedOrStarted() async throws {
        let calls = RecordedStartCalls()
        calls.badTarget = true
        do { _ = try await launch(calls, bridge: true); XCTFail("must throw") } catch {}
        XCTAssertEqual(calls.calls.count, 2, "\(calls.calls)")
    }

    func testAReplyForAnotherJobIsAFailureNotAFollow() async throws {
        for reply in [#"{"ok": true, "job": 42, "session": "job-42", "clone": "/Users/owner/Developer/sandbox/jobs/job-42", "branch": "job/42", "state": "started"}"#,
                      #"{"ok": true, "job": 41, "session": "job-41", "clone": "/Users/owner/Developer/sandbox/jobs/../x/job-41", "branch": "job/41", "state": "started"}"#,
                      #"{"ok": true, "job": 41, "session": "job-41", "branch": "job/41", "state": "started"}"#,
                      #"{"ok": true, "job": 41, "session": "job-41", "clone": "\#(Self.clone)", "branch": "job/41", "state": "exited"}"#] {
            let calls = RecordedStartCalls()
            calls.startReply = reply
            do { _ = try await launch(calls, bridge: true); XCTFail("must throw: \(reply)") } catch {}
            XCTAssertFalse(calls.calls.contains { $0.contains("tmux") }, reply)
        }
    }

    func testTheSecondLayerCheckRunsBeforeTheBridge() async throws {
        let calls = RecordedStartCalls()
        var job = Self.job
        job.task = "/compact everything"
        do {
            _ = try await JobStart.launch(job, throughBridge: true, home: Self.home, testDigest: nil, calls: calls,
                                          checks: nil, current: { true }, learned: { _ in })
            XCTFail("must throw")
        } catch {}
        XCTAssertEqual(calls.calls, ["connect"], "JobStart.check refuses before any bridge call")
        let other = RecordedStartCalls()
        do { _ = try await launch(other, bridge: true, current: { false }); XCTFail("must throw") } catch {}
        XCTAssertEqual(other.calls, ["connect"], "another active Mac: nothing sent")
    }

    // Review N1: after `start` was sent, a timeout or a reply the app cannot use may hide a running job.

    func testATimeoutAfterStartSaysLookAndPointsTheGitCheckAtTheClone() async throws {
        let calls = RecordedStartCalls()
        calls.startError = TimedOut()
        let checks = try gitChecks()
        do {
            _ = try await launch(calls, bridge: true, checks: checks)
            XCTFail("must throw")
        } catch {
            XCTAssertTrue(error is JobStart.Rejected)
            XCTAssertTrue(error.localizedDescription.contains("the bridge did not answer in time; job 41 may be running on the Mac in session job-41. Look before you do anything else"), error.localizedDescription)
            XCTAssertLessThanOrEqual(error.localizedDescription.count, 200)
        }
        XCTAssertFalse(calls.calls.contains { $0.contains("tmux") || $0.contains(Tmux.startedMarker) }, "\(calls.calls)")
        XCTAssertEqual(calls.calls.filter { $0.hasPrefix(Bridge.program + " start ") }.count, 1, "no second start")
        XCTAssertEqual(checks.folder(ended(41, status: "failed")), Self.clone, "the failed card's check reads the clone")
    }

    func testAMismatchedReplyAlsoPointsTheGitCheckAtTheClone() async throws {
        let calls = RecordedStartCalls()
        calls.startReply = #"{"ok": true, "job": 42, "session": "job-42", "clone": "/Users/owner/Developer/sandbox/jobs/job-42", "branch": "job/42", "state": "started"}"#
        let checks = try gitChecks()
        do { _ = try await launch(calls, bridge: true, checks: checks); XCTFail("must throw") } catch {
            XCTAssertTrue(error.localizedDescription.contains("job 41 may be running on the Mac in session job-41"), error.localizedDescription)
        }
        XCTAssertEqual(checks.folder(ended(41, status: "failed")), Self.clone)
    }

    func testARefusalNotesNoClone() async throws {
        let calls = RecordedStartCalls()
        calls.startReply = #"{"ok": false, "error": "Refused: the breaker is on"}"#
        let checks = try gitChecks()
        do { _ = try await launch(calls, bridge: true, checks: checks); XCTFail("must throw") } catch {}
        XCTAssertEqual(checks.folder(ended(41, status: "failed")), Self.path)
        XCTAssertNil(checks.start(ended(41, status: "failed")))
    }

    // Review N2: the glue ChatView had (`noteStart` with the clone and the clock) is in `launch` now; ChatView passes
    // the setting and its `JobGitCheck` only.

    func testLaunchNotesTheCloneAndClockOnlyForABridgeStart() async throws {
        let on = try gitChecks()
        _ = try await launch(RecordedStartCalls(), bridge: true, checks: on)
        XCTAssertEqual(on.folder(ended(41)), Self.clone)
        XCTAssertNotNil(on.start(ended(41)))
        let off = try gitChecks()
        _ = try await launch(RecordedStartCalls(), bridge: false, checks: off)
        XCTAssertEqual(off.folder(ended(41)), Self.path)
        XCTAssertNotNil(off.start(ended(41)), "the tmux start still dates the check")
    }

    // The setting.

    func testTheSettingIsOffByDefaultAndTheAgentCannotChangeIt() throws {
        XCTAssertFalse(SettingsKey.bridgeStartDefault)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "item195-\(UUID().uuidString)"))
        XCTAssertFalse(defaults.bool(forKey: SettingsKey.bridgeStart))
        let entry = try XCTUnwrap(AgentSurface.entry("job.start-through-bridge"))
        XCTAssertEqual(entry.safety, .deny)
        XCTAssertNil(entry.target)
        XCTAssertNil(AgentRouter.resolve(id: entry.id, remote: true))
        XCTAssertNil(AppCard.make(.init(id: entry.id), remote: true))
    }

    // Items 141, 191, 193, 194: the git check reads the clone the bridge returned.

    func testTheGitCheckReadsTheCloneOfABridgeJob() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "item195-\(UUID().uuidString)"))
        var mac = Host(name: "Mac", hostname: "example.invalid", username: "owner")
        mac.id = UUID()
        let checks = JobGitCheck(mac: mac, user: "agent", defaults: defaults)
        checks.takeSnapshot([])
        func job(_ id: Int) -> Assistant.Job {
            Assistant.Job(id: id, session: "job-\(id)", repo: "widget", path: Self.path, tier: "Default", model: "opus",
                          task: "Fix it", status: "finished", lastEvent: "stop", updatedAt: "2026-12-16T09:00:00Z", archivedAt: nil)
        }
        checks.noteStart(job: 41, path: Self.path, clock: "1765900000", clone: Self.clone)
        checks.noteStart(job: 40, path: Self.path, clock: "1765900000")
        XCTAssertEqual(checks.folder(job(41)), Self.clone)
        XCTAssertEqual(checks.folder(job(40)), Self.path, "a tmux job keeps its folder")
        XCTAssertNotNil(checks.start(job(41)), "the clock still dates the check")
        guard case .pending(let words)? = checks.shown(job(41)) else { return XCTFail("pending") }
        XCTAssertTrue(words.contains(Self.clone))
        var read: [String] = []
        let task = checks.run([job(41), job(40)], reach: .ready, check: { path, _ in
            read.append(path)
            return JobGitGuard.Report(complete: true, checked: 1, findings: [])
        }, posted: {})
        await task?.value
        XCTAssertEqual(read, [Self.clone, Self.path])
        XCTAssertFalse(checks.holds(job(41)), "a clean check of the clone releases the review")
    }
}
