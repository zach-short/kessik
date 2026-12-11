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
