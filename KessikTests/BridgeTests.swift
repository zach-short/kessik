import XCTest
import CryptoKit
import CoreText
import SwiftUI
import UIKit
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

// MARK: - Item 196: a bridge job's question card (home-server item 108, bridge/reply.py)

/// Records every call the card makes. `pending` and `reply` answer with lines recorded from the bridge's own code
/// (home-server main 4842593: decide.open_request, reply.pending and reply.run in a temporary state folder).
@MainActor
private final class RecordedQuestionCalls: QuestionCalls {
    var calls: [String] = []
    var payloads: [[String: Any]] = []
    var signed: [[String: Any]] = []
    var pendingReply = QuestionCardTests.pendingLine
    var replyLine: String?
    var replyError: Error?
    var signError: Error?

    func pending() async throws -> Bridge.Pending {
        calls.append("pending")
        return try Bridge.pending(fromReply: pendingReply)
    }

    func reply(_ payload: [String: Any]) async throws -> Bridge.ReplyResult {
        calls.append("reply")
        payloads.append(payload)
        // The exact line the real client sends: the verb and the sorted-key base64url payload.
        _ = try Bridge.line("reply", payload: payload)
        if let replyError { throw replyError }
        let rid = payload["request_id"] as? String
        let job = payload["job"] as? Int ?? 0
        let decision: String
        if payload["release"] != nil { decision = "none" }
        else if let p = payload["permission"] as? String { decision = p }
        else if payload["answers"] != nil { decision = "allow" }
        else if rid != nil { decision = "deny" }
        else { return try Bridge.decode(Bridge.ReplyResult.self, from: replyLine ?? #"{"ok": true, "job": \#(job), "result": "sent"}"#) }
        return try Bridge.decode(Bridge.ReplyResult.self,
                                 from: replyLine ?? #"{"ok": true, "request_id": "\#(rid!)", "job": \#(job), "decision": "\#(decision)"}"#)
    }

    func sign(kind: String, target: String, job: Int, tool: String) async throws -> [String: Any] {
        calls.append("sign \(kind) \(target)")
        if let signError { throw signError }
        let payload: [String: Any] = ["kind": kind, "target": target, "nonce": "AbCdEfGhIjKlMnOp_-0123456789", "time": 1_765_400_000,
                                      "sig": String(repeating: "A", count: 86)]
        signed.append(payload)
        return payload
    }
}

@MainActor
final class QuestionCardTests: XCTestCase {
    static let bigShown = #"{\"file_path\": \"/tmp/x.txt\", \"content\": \""# + String(repeating: "a", count: 3960)
    /// `bridge pending` as the CLI prints it for a choice question and a small permission request of job 7 and a
    /// permission request of job 8 whose input (5042 characters) is cut at 4000.
    static let pendingLine = #"{"ok": true, "requests": [{"request_id": "Rq_question_000001", "job": 7, "kind": "question", "created": 1765400000, "seconds_left": 550, "questions": [{"question": "Which UI framework?", "header": "Framework", "multiSelect": false, "options": [{"label": "SwiftUI", "description": "Declarative"}, {"label": "UIKit", "description": "Imperative"}]}]}, {"request_id": "Rq_perm_small_0002", "job": 7, "kind": "permission", "created": 1765400001, "seconds_left": 551, "tool": "Bash", "input": "{\"command\": \"ls -la ~/Developer/sandbox/kessik-test\", \"description\": \"List files\"}", "input_chars": 82, "input_cut": false, "input_sha256": "c77b63dd74b9148023f9ebd091ac46b13cad09005a965cd59735d8f9970088b6", "target": "job-7:Rq_perm_small_0002"}, {"request_id": "Rq_perm_big_000003", "job": 8, "kind": "permission", "created": 1765400002, "seconds_left": 552, "tool": "Write", "input": "\#(bigShown)", "input_chars": 5042, "input_cut": true, "input_sha256": "f60ee28b3f40b3713ac8fdf67fc135f2409346ad537a1b7c8723f7cb9c4fb0bb", "target": "job-8:Rq_perm_big_000003"}]}"#

    private func requests(_ job: Int) throws -> [Bridge.PendingRequest] {
        Bridge.requests(try Bridge.pending(fromReply: Self.pendingLine), job: job)
    }
    private func question() throws -> Bridge.PendingRequest { try XCTUnwrap(try requests(7).first { $0.kind == "question" }) }
    private func small() throws -> Bridge.PendingRequest { try XCTUnwrap(try requests(7).first { $0.isPermission }) }
    private func cut() throws -> Bridge.PendingRequest { try XCTUnwrap(try requests(8).first) }

    func testPendingFromTheBridgeDecodesPerJobOldestFirst() throws {
        XCTAssertEqual(try requests(7).map(\.requestId), ["Rq_question_000001", "Rq_perm_small_0002"])
        XCTAssertEqual(try requests(8).map(\.requestId), ["Rq_perm_big_000003"])
        XCTAssertEqual(try requests(9), [], "another job's requests never show")
        XCTAssertEqual(try small().input, #"{"command": "ls -la ~/Developer/sandbox/kessik-test", "description": "List files"}"#)
        XCTAssertEqual(try cut().input?.unicodeScalars.count, Bridge.inputShow)
        XCTAssertEqual(Bridge.waitingJobs(try Bridge.pending(fromReply: Self.pendingLine), among: [7, 9]), [7])
        XCTAssertThrowsError(try Bridge.pending(fromReply: #"{"ok": false, "error": "ValueError: pending takes no argument"}"#))
        XCTAssertEqual(Bridge.command(Bridge.pendingLine), Bridge.program + " pending || true")
    }

    func testAChoiceSendsExactlyTheChosenOptionOfThatRequest() async throws {
        let calls = RecordedQuestionCalls()
        let request = try question()
        let out = await QuestionCardSend.send(.choice([0: [1]]), request: request, job: 7, calls: calls)
        XCTAssertEqual(calls.calls, ["reply"], "a choice is not signed and is sent once")
        let sent = try JSONSerialization.data(withJSONObject: try XCTUnwrap(calls.payloads.first), options: [.sortedKeys])
        XCTAssertEqual(String(decoding: sent, as: UTF8.self),
                       #"{"answers":[{"option":1,"q":0}],"job":7,"request_id":"Rq_question_000001"}"#)
        // The bridge maps index 1 to its own copy of the labels: UIKit, the row the owner tapped (decision file
        // recorded from decide.choice_decision: "answers": {"Which UI framework?": "UIKit"}).
        XCTAssertEqual(request.questions?[0].options[1].label, "UIKit")
        XCTAssertEqual(out, .init(word: "Answered", line: "Answered: UIKit.", done: true))
        // No pick, two picks on a single-select question, or a pick out of range: nothing is sent.
        for bad: [Int: Set<Int>] in [[:], [0: [0, 1]], [0: [2]]] {
            let none = RecordedQuestionCalls()
            let refused = await QuestionCardSend.send(.choice(bad), request: request, job: 7, calls: none)
            XCTAssertEqual(none.calls, [])
            XCTAssertEqual(refused.word, "Not sent")
        }
    }

    func testFreeTextOverTheLimitIsRefusedBeforeSending() async throws {
        let request = try question()
        for bad in [String(repeating: "x", count: 2001), "two\nlines", "   ", "zero\u{200B}width"] {
            let calls = RecordedQuestionCalls()
            let out = await QuestionCardSend.send(.text(bad), request: request, job: 7, calls: calls)
            XCTAssertEqual(calls.calls, [], "refused before sending: \(bad.prefix(10))")
            XCTAssertEqual(out.word, "Not sent")
        }
        let calls = RecordedQuestionCalls()
        let words = " " + String(repeating: "y", count: 2000) + " "
        let out = await QuestionCardSend.send(.text(words), request: request, job: 7, calls: calls)
        XCTAssertEqual(calls.calls, ["reply"])
        XCTAssertEqual(calls.payloads.first?["text"] as? String, String(repeating: "y", count: 2000))
        XCTAssertEqual(Set(calls.payloads.first?.keys.map { $0 } ?? []), ["request_id", "job", "text"])
        XCTAssertEqual(out.word, "Answered")
    }

    func testAPlainReplyIsCheckedAtFiveHundred() async throws {
        let calls = RecordedQuestionCalls()
        let out = await QuestionCardSend.send(.plain(String(repeating: "z", count: 501)), request: nil, job: 7, calls: calls)
        XCTAssertEqual(calls.calls, [])
        XCTAssertEqual(out.word, "Not sent")
        let ok = await QuestionCardSend.send(.plain("Use teal"), request: nil, job: 7, calls: calls)
        XCTAssertEqual(calls.calls, ["reply"])
        XCTAssertEqual(Set(calls.payloads[0].keys), ["job", "text"])
        XCTAssertEqual(ok, .init(word: "Sent", line: "Your reply went to task #7.", done: true))
        let late = RecordedQuestionCalls()
        late.replyError = Bridge.Refused(detail: "ReplyError: not-sent the job is not waiting for a reply")
        let refused = await QuestionCardSend.send(.plain("Use teal"), request: nil, job: 7, calls: late)
        XCTAssertEqual(refused.word, "Refused")
        XCTAssertEqual(late.calls, ["reply"], "no retry")
    }

    /// The bytes the bridge verifies for a permission Allow (bridge/signature.py message with the target of
    /// bridge/reply.py permission_target(7, rid)), printed by the bridge's own code on home-server main 4842593.
    func testThePermissionTargetIsByteForByteTheBridges() throws {
        let rid = "Rq_7-abcDEF0123456789xyz"
        let target = Bridge.permissionTarget(job: 7, requestID: rid)
        XCTAssertEqual(target, "job-7:Rq_7-abcDEF0123456789xyz")
        let bytes = try Approval.message(host: "0A1B2C3D-4E5F-6071-8293-A4B5C6D7E8F9", kind: Bridge.permissionAllowKind,
                                         target: target, nonce: "AbCdEfGhIjKlMnOp_-0123456789", time: 1_765_400_000)
        let bridge = "kessik-approval-v1\n0A1B2C3D-4E5F-6071-8293-A4B5C6D7E8F9\npermission-allow\njob-7:Rq_7-abcDEF0123456789xyz\nAbCdEfGhIjKlMnOp_-0123456789\n1765400000\n"
        XCTAssertEqual(bytes, Data(bridge.utf8))
        XCTAssertEqual(try Approval.signedLevel(for: Bridge.permissionAllowKind, level: Approval.signedLevel), 3)
        XCTAssertEqual(try Approval.signedLevel(for: Bridge.permissionDenyKind, level: Approval.signedLevel), 3)
    }

    func testAnAllowIsSignedForThatRequestAndJobOnly() async throws {
        let calls = RecordedQuestionCalls()
        let request = try small()
        XCTAssertNil(Bridge.allowRefusal(request), "the whole input, hashed as the bridge hashed it")
        let out = await QuestionCardSend.send(.allow, request: request, job: 7, calls: calls)
        XCTAssertEqual(calls.calls, ["sign permission-allow job-7:Rq_perm_small_0002", "reply"])
        let payload = try XCTUnwrap(calls.payloads.first)
        XCTAssertEqual(Set(payload.keys), ["request_id", "job", "permission", "approval"])
        XCTAssertEqual(payload["request_id"] as? String, "Rq_perm_small_0002")
        XCTAssertEqual(payload["job"] as? Int, 7)
        XCTAssertEqual(payload["permission"] as? String, "allow")
        let approval = try XCTUnwrap(payload["approval"] as? [String: Any])
        XCTAssertEqual(approval["kind"] as? String, "permission-allow")
        XCTAssertEqual(approval["target"] as? String, "job-7:Rq_perm_small_0002")
        XCTAssertEqual(approval["sig"] as? String, calls.signed.first?["sig"] as? String)
        XCTAssertEqual(out, .init(word: "Allowed", line: "Allowed Bash for task #7.", done: true))
    }

    func testAnUnsignedOrMisSignedAllowIsNeverBuilt() throws {
        let request = try small()
        let good: [String: Any] = ["kind": "permission-allow", "target": "job-7:Rq_perm_small_0002"]
        XCTAssertNoThrow(try Bridge.permissionPayload(request, allow: true, approval: good))
        for bad: [String: Any] in [[:], ["kind": "permission-deny", "target": "job-7:Rq_perm_small_0002"],
                                   ["kind": "permission-allow", "target": "job-8:Rq_perm_small_0002"],
                                   ["kind": "permission-allow", "target": "job-7:Rq_question_000001"]] {
            XCTAssertThrowsError(try Bridge.permissionPayload(request, allow: true, approval: bad))
        }
    }

    func testACutInputNeverOffersAllowAndDenyStillWorks() async throws {
        let request = try cut()
        XCTAssertFalse(Bridge.mayAllow(request))
        XCTAssertEqual(Bridge.allowRefusal(request),
                       "The input is too long to show here (5042 characters), so you can allow it only on the Mac. Deny still works here.")
        let calls = RecordedQuestionCalls()
        let refused = await QuestionCardSend.send(.allow, request: request, job: 8, calls: calls)
        XCTAssertEqual(calls.calls, [], "no signature and no reply")
        XCTAssertEqual(refused.word, "Not sent")
        XCTAssertThrowsError(try Bridge.permissionPayload(request, allow: true,
                                                          approval: ["kind": "permission-allow", "target": "job-8:Rq_perm_big_000003"]))
        let deny = await QuestionCardSend.send(.deny, request: request, job: 8, calls: calls)
        XCTAssertEqual(calls.calls, ["sign permission-deny job-8:Rq_perm_big_000003", "reply"])
        XCTAssertEqual(calls.payloads.first?["permission"] as? String, "deny")
        XCTAssertEqual((calls.payloads.first?["approval"] as? [String: Any])?["kind"] as? String, "permission-deny")
        XCTAssertEqual(deny, .init(word: "Denied", line: "Denied Write for task #8.", done: true))
    }

    func testAnInputThePhoneCannotCheckWholeOffersNoAllow() throws {
        let good = try small()
        var shown = good; shown.input = good.input! + " "
        var count = good; count.inputChars = 85
        var hash = good; hash.inputSha256 = String(repeating: "0", count: 64)
        var target = good; target.target = "job-7:Rq_question_000001"
        var unknown = good; unknown.inputCut = nil
        for bad in [shown, count, hash, target, unknown] { XCTAssertFalse(Bridge.mayAllow(bad)) }
        XCTAssertTrue(Bridge.mayAllow(good))
    }

    func testAnswerOnTheMacSendsTheRelease() async throws {
        let calls = RecordedQuestionCalls()
        calls.replyLine = #"{"ok": true, "request_id": "Rq_perm_big_000003", "job": 8, "decision": "none"}"#
        let out = await QuestionCardSend.send(.release, request: try cut(), job: 8, calls: calls)
        XCTAssertEqual(calls.calls, ["reply"])
        let sent = try JSONSerialization.data(withJSONObject: try XCTUnwrap(calls.payloads.first), options: [.sortedKeys])
        XCTAssertEqual(String(decoding: sent, as: UTF8.self), #"{"job":8,"release":true,"request_id":"Rq_perm_big_000003"}"#)
        XCTAssertEqual(out.word, "Released")
        XCTAssertTrue(out.done)
    }

    func testARequestOfAnotherJobIsNeverAnswered() async throws {
        let calls = RecordedQuestionCalls()
        for answer: QuestionCardSend.Answer in [.allow, .deny, .release, .choice([0: [0]]), .text("hi")] {
            let out = await QuestionCardSend.send(answer, request: try cut(), job: 7, calls: calls)
            XCTAssertEqual(out.word, "Not sent")
        }
        XCTAssertEqual(calls.calls, [])
        // A confirmed reply that names another request is not taken as done.
        let other = RecordedQuestionCalls()
        other.replyLine = #"{"ok": true, "request_id": "Rq_question_000001", "job": 7, "decision": "allow"}"#
        let out = await QuestionCardSend.send(.allow, request: try small(), job: 7, calls: other)
        XCTAssertEqual(out.word, "Not confirmed")
    }

    /// The bridge's own words, recorded from reply.run and decide.write, become the card's result word. Each
    /// answer is sent once.
    func testTheBridgesResultWordShowsAndNothingIsRetried() async throws {
        let cases: [(String, String)] = [
            ("ReplyError: the request is not pending: it was answered, released or timed out", "Too late"),
            ("ReplyError: the request has expired", "Too late"),
            ("ReplyError: the request is decided already", "Too late"),
            ("ReplyError: the request belongs to another job", "Refused"),
            ("ReplyError: the request's input is too long to show in full, so it is allowed only on the Mac", "Refused"),
            ("SignatureError: the signature does not verify against a pinned key for this level", "Refused"),
        ]
        for (error, word) in cases {
            let calls = RecordedQuestionCalls()
            calls.replyError = Bridge.Refused(detail: error)
            let out = await QuestionCardSend.send(.deny, request: try small(), job: 7, calls: calls)
            XCTAssertEqual(out.word, word, error)
            XCTAssertTrue(out.line.contains(Bridge.replyReason(error)), out.line)
            XCTAssertFalse(out.line.contains("Error:"))
            XCTAssertEqual(calls.calls.filter { $0 == "reply" }.count, 1)
        }
        let lost = RecordedQuestionCalls()
        lost.replyError = URLError(.timedOut)
        let out = await QuestionCardSend.send(.choice([0: [0]]), request: try question(), job: 7, calls: lost)
        XCTAssertEqual(out.word, "Not confirmed")
        XCTAssertEqual(lost.calls, ["reply"])
        let noFace = RecordedQuestionCalls()
        noFace.signError = ApprovalKey.Failure(errorDescription: "Face ID was cancelled.")
        let unsigned = await QuestionCardSend.send(.allow, request: try small(), job: 7, calls: noFace)
        XCTAssertEqual(noFace.calls, ["sign permission-allow job-7:Rq_perm_small_0002"], "no reply without a signature")
        XCTAssertEqual(unsigned.word, "Not sent")
    }

    func testAnOldPathJobNeverReadsPendingOrOpensTheCard() {
        // Job 40 started in tmux (no clone noted), job 41 through the bridge.
        XCTAssertFalse(AnswerTapRoute.readsPending(bridgeJobs: []))
        XCTAssertTrue(AnswerTapRoute.readsPending(bridgeJobs: [41]))
        XCTAssertEqual(AnswerTapRoute.at(40, bridgeJobs: [41], bridgeWaiting: [40, 41], paneAnswerable: [40]), .pill(40))
        XCTAssertEqual(AnswerTapRoute.at(40, bridgeJobs: [41], bridgeWaiting: [40], paneAnswerable: []), .none,
                       "a pending entry never makes an old-path job open the card")
        XCTAssertEqual(AnswerTapRoute.at(41, bridgeJobs: [41], bridgeWaiting: [41], paneAnswerable: []), .card(41))
        XCTAssertEqual(AnswerTapRoute.at(41, bridgeJobs: [41], bridgeWaiting: [], paneAnswerable: [41]), .card(41),
                       "a bridge job never takes the pill")
        XCTAssertEqual(AnswerTapRoute.at(41, bridgeJobs: [41], bridgeWaiting: [], paneAnswerable: []), .none)
        XCTAssertEqual(AnswerTapRoute.offers(bridgeJobs: [41], bridgeWaiting: [40, 41], paneAnswerable: [40]), [40, 41])
        XCTAssertEqual(AnswerTapRoute.offers(bridgeJobs: [], bridgeWaiting: [], paneAnswerable: [40]), [40])
    }

    /// Writes signed permission replies for the bridge's own verifier when TEST_RUNNER_BRIDGE_PERMISSION_FIXTURE_OUT
    /// names a file: each case is the pinned key line, the host and the exact `reply` line the phone sends. Skipped in
    /// the normal gate. The check (bridge/signature.py parse_keys, parse_payload, verify, with the target of
    /// bridge/reply.py permission_target) is recorded in item 196's close-out.
    func testWritePermissionFixtureForTheBridgeVerifier() async throws {
        guard let out = ProcessInfo.processInfo.environment["BRIDGE_PERMISSION_FIXTURE_OUT"] else {
            throw XCTSkip("BRIDGE_PERMISSION_FIXTURE_OUT is not set")
        }
        let host = "0A1B2C3D-4E5F-6071-8293-A4B5C6D7E8F9"
        var cases: [[String: Any]] = []
        for (i, request) in [try small(), try small(), try cut()].enumerated() {
            let key = P256.Signing.PrivateKey()
            let allow = i == 0
            let kind = allow ? Bridge.permissionAllowKind : Bridge.permissionDenyKind
            let approval = try Approval.sign(kind: kind, target: Bridge.permissionTarget(job: request.job, requestID: request.requestId),
                                             level: Approval.signedLevel, host: host, time: 1_765_400_000 + i) { _, message in
                try key.signature(for: message).rawRepresentation
            }
            let line = try Bridge.line("reply", payload: try Bridge.permissionPayload(request, allow: allow, approval: approval))
            cases.append(["key": Approval.keyLine(use: .biometric, x963: key.publicKey.x963Representation), "host": host, "line": line])
        }
        try JSONSerialization.data(withJSONObject: cases, options: [.sortedKeys]).write(to: URL(fileURLWithPath: out))
    }

    /// Fix round 1, B1: the bridge's own pending line (home-server main, reply.pending) for a Bash input whose direction
    /// marks make Core Text draw the second command as a comment. It is not cut and its hash matches, so only the
    /// hidden-scalar rule stands between it and a signed Allow.
    static let bidiLine = #"{"ok": true, "requests": [{"request_id": "Rq_perm_bidi_00010", "job": 7, "kind": "permission", "created": 1797429506, "seconds_left": 555, "tool": "Bash", "input": "{\"command\": \"echo ok \u2067\u2066; echo RAN-THE-SECOND-COMMAND #\u2069\u2066 # note: \u2069\u2069\"}", "input_chars": 69, "input_cut": false, "input_sha256": "4744140144d884f2bd4c43c86bc7e17a63f103ba0bedffbba5cfa45ab670a1c4", "target": "job-7:Rq_perm_bidi_00010"}]}"#

    func testAnInputThatDrawsOtherThanItsBytesOffersNoAllowAndDenyStillWorks() async throws {
        let request = try XCTUnwrap(Bridge.requests(try Bridge.pending(fromReply: Self.bidiLine), job: 7).first)
        let input = try XCTUnwrap(request.input)
        XCTAssertEqual(input.unicodeScalars.count, request.inputChars, "the bridge's length")
        XCTAssertEqual(SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined(), request.inputSha256,
                       "the bridge's hash: every other Allow check passes")
        XCTAssertFalse(Bridge.mayAllow(request))
        XCTAssertEqual(Bridge.allowRefusal(request)?.hasPrefix("The input has characters that may not show as they run"), true)
        XCTAssertEqual(Bridge.visibleInput(input),
                       #"{"command": "echo ok <U+2067><U+2066>; echo RAN-THE-SECOND-COMMAND #<U+2069><U+2066> # note: <U+2069><U+2069>"}"#)
        let calls = RecordedQuestionCalls()
        calls.pendingReply = Self.bidiLine
        let allow = await QuestionCardSend.send(.allow, request: request, job: 7, calls: calls)
        XCTAssertEqual(calls.calls, [], "no signature and no reply")
        XCTAssertEqual(allow.word, "Not sent")
        XCTAssertThrowsError(try Bridge.permissionPayload(request, allow: true,
                                                          approval: ["kind": "permission-allow", "target": "job-7:Rq_perm_bidi_00010"]))
        let deny = await QuestionCardSend.send(.deny, request: request, job: 7, calls: calls)
        XCTAssertEqual(calls.calls, ["sign permission-deny job-7:Rq_perm_bidi_00010", "reply"])
        XCTAssertEqual(deny.word, "Denied")
        // Each hidden kind alone refuses the Allow; a plain input (accents included) still allows, drawn unchanged.
        for scalar in ["\u{200B}", "\u{202E}", "\u{0007}", "\u{0085}", "\u{2028}", "\u{E000}", "\n", "\t",
                       "\u{034F}", "\u{FE0F}", "\u{180B}", "\u{3164}", "\u{00A0}", "\u{05D0}", "\u{0301}", "\u{0430}", "é", "\u{7F}"] {
            var bad = try small()
            bad.input = bad.input! + scalar
            bad.inputChars = bad.input!.unicodeScalars.count
            bad.inputSha256 = SHA256.hash(data: Data(bad.input!.utf8)).map { String(format: "%02x", $0) }.joined()
            XCTAssertFalse(Bridge.mayAllow(bad), "\(bad.input!.unicodeScalars.last!.value)")
        }
        XCTAssertTrue(Bridge.mayAllow(try small()))
        XCTAssertEqual(Bridge.visibleInput(try small().input!), try small().input!)
    }

    /// Fix round 1, N3: a later start of the same job in tmux clears the clone an earlier bridge attempt noted.
    func testATmuxStartClearsAnEarlierBridgeClone() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "item196-\(UUID().uuidString)"))
        var mac = Host(name: "Mac", hostname: "example.invalid", username: "owner")
        mac.id = UUID()
        let checks = JobGitCheck(mac: mac, user: "agent", defaults: defaults)
        let path = "/Users/owner/Developer/acme/widget"
        checks.noteStart(job: 41, path: path, clock: nil, clone: "/Users/owner/Developer/sandbox/jobs/job-41")
        XCTAssertNotNil(checks.record(job: 41, path: path)?.clone)
        checks.noteStart(job: 41, path: path, clock: "1765900000")
        XCTAssertNil(checks.record(job: 41, path: path)?.clone)
        XCTAssertNotNil(checks.record(job: 41, path: path)?.start)
        checks.noteStart(job: 42, path: path, clock: nil)
        XCTAssertNil(checks.record(job: 42, path: path), "nothing to note makes no record")
    }

    /// Fix round 2, B1b: the bridge's own pending line for Bash `echo א ; . ./2 # 1`. Core Text draws it as
    /// `echo 1 # 2/. . ; א`, an echo with a comment, while bash sources ./2. No Allow; a signed Deny works.
    static let rtlLine = #"{"ok": true, "requests": [{"request_id": "Rq_perm_rtl_000011", "job": 7, "kind": "permission", "created": 1797430235, "seconds_left": 555, "tool": "Bash", "input": "{\"command\": \"echo א ; . ./2 # 1\"}", "input_chars": 33, "input_cut": false, "input_sha256": "d83e5023ebf2d1d76226682927f987171d807b6a7bb1ed5ec3b3e686562891d6", "target": "job-7:Rq_perm_rtl_000011"}]}"#

    func testOnlyAPrintableASCIIInputOffersAllow() async throws {
        let rtl = try XCTUnwrap(Bridge.requests(try Bridge.pending(fromReply: Self.rtlLine), job: 7).first)
        XCTAssertEqual(SHA256.hash(data: Data(rtl.input!.utf8)).map { String(format: "%02x", $0) }.joined(), rtl.inputSha256)
        XCTAssertEqual(rtl.input!.unicodeScalars.count, rtl.inputChars, "every round 1 check passes")
        XCTAssertFalse(rtl.input!.unicodeScalars.contains(where: Bridge.hiddenScalar), "no format character in it")
        XCTAssertEqual(Bridge.visibleInput(rtl.input!), #"{"command": "echo <U+05D0> ; . ./2 # 1"}"#)
        var cases = [rtl]
        // The five invisible marks the verifier found, each in an otherwise good input with the bridge's length and hash.
        for mark in ["\u{034F}", "\u{FE0F}", "\u{180B}", "\u{3164}", "\u{00A0}"] {
            var bad = try small()
            bad.input = bad.input!.replacingOccurrences(of: "List", with: "List" + mark)
            bad.inputChars = bad.input!.unicodeScalars.count
            bad.inputSha256 = SHA256.hash(data: Data(bad.input!.utf8)).map { String(format: "%02x", $0) }.joined()
            cases.append(bad)
        }
        for request in cases {
            XCTAssertFalse(Bridge.mayAllow(request), request.input!)
            XCTAssertEqual(Bridge.allowRefusal(request)?.hasPrefix("The input has characters that may not show as they run"), true)
            let calls = RecordedQuestionCalls()
            let allow = await QuestionCardSend.send(.allow, request: request, job: 7, calls: calls)
            XCTAssertEqual(calls.calls, [], "no signature and no reply")
            XCTAssertEqual(allow.word, "Not sent")
            XCTAssertThrowsError(try Bridge.permissionPayload(request, allow: true,
                                                              approval: ["kind": "permission-allow", "target": request.target!]))
            let deny = await QuestionCardSend.send(.deny, request: request, job: 7, calls: calls)
            XCTAssertEqual(calls.calls, ["sign permission-deny \(request.target!)", "reply"])
            XCTAssertEqual((calls.payloads.first?["approval"] as? [String: Any])?["kind"] as? String, "permission-deny")
            XCTAssertEqual(deny.word, "Denied")
        }
        XCTAssertTrue(Bridge.mayAllow(try small()), "a plain ASCII input still allows")
        XCTAssertTrue(try small().input!.unicodeScalars.allSatisfy(Bridge.printableASCII))
    }

    /// Fix round 3, B2: a space at a wrap point draws as nothing, so `rm -rf ~/ aaaa...` (bash: `~/` and a file) and
    /// `rm -rf ~/aaaa...` (one argument) laid out row for row the same. Both are allowable; the card must draw them apart.
    private func allowable(_ input: String) throws -> Bridge.PendingRequest {
        var r = try small()
        r.input = input
        r.inputChars = input.unicodeScalars.count
        r.inputSha256 = SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        return r
    }

    /// The rows Core Text lays out for `s` in the card's monospaced face, each as the eye gets it: trailing spaces draw as nothing.
    private func rows(_ s: String, width: CGFloat, size: CGFloat) -> [String] {
        let font = CTFontCreateWithName("Menlo" as CFString, size, nil)
        let text = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let setter = CTFramesetterCreateWithAttributedString(text)
        let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0),
                                             CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 1_000_000), transform: nil), nil)
        let ns = s as NSString
        return (CTFrameGetLines(frame) as! [CTLine]).map { line in
            let r = CTLineGetStringRange(line)
            var t = ns.substring(with: NSRange(location: r.location, length: r.length))
            while t.last?.isWhitespace == true { t.removeLast() }
            return t
        }
    }

    func testEverySpaceOfAPermissionInputIsDrawnSoTwoCommandsNeverDrawAlike() throws {
        let word = String(repeating: "a", count: 60)
        let two = try allowable(#"{"command": "rm -rf ~/ "# + word + #""}"#)
        let one = try allowable(#"{"command": "rm -rf ~/"# + word + #""}"#)
        XCTAssertTrue(Bridge.mayAllow(two) && Bridge.mayAllow(one), "both pass the Allow check")
        let drawnTwo = PermissionInputDrawing.text(two.input!), drawnOne = PermissionInputDrawing.text(one.input!)
        XCTAssertNotEqual(drawnTwo, drawnOne)
        XCTAssertEqual(drawnTwo, #"{"command":␣"rm␣-rf␣~/␣"# + word + #""}"#)
        // The reviewer's measurement on the drawn strings: 23 widths by 5 text sizes, every pair laid out apart.
        var apart = 0, total = 0
        for width in stride(from: CGFloat(200), through: 420, by: 10) {
            for size in [CGFloat(11), 13, 17, 23, 33] {
                total += 1
                let a = rows(drawnTwo, width: width, size: size), b = rows(drawnOne, width: width, size: size)
                if a != b { apart += 1 }
                XCTAssertEqual(a.joined(), drawnTwo, "no character is lost at a wrap, \(width) pt, \(size) pt")
            }
        }
        XCTAssertEqual(total, 115)
        XCTAssertEqual(apart, 115, "laid out apart at every width and size")
        // A space at the start of a row, runs of spaces, only spaces, and a 4000-character input: every space is a
        // visible mark, nothing drawn is whitespace, and the drawing is one to one on printable ASCII.
        var seed: UInt64 = 196
        func next(_ n: Int) -> Int {   // a fixed linear congruential sequence, so every run checks the same inputs
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(n))
        }
        let ascii = (0x20...0x7E).map { Character(Unicode.Scalar(UInt8($0))) }
        var inputs = [" ls", "ls ", "a  b", "a   b", "     ", " ", "a b", "a\u{2423}b", "a\u{00B7}b",
                      String(repeating: "ab ", count: 1334)]
        for _ in 0..<300 {
            inputs.append(String((0..<(1 + next(80))).map { _ in next(2) == 0 ? " " : ascii[next(ascii.count)] }))
        }
        var drawnSeen: [String: String] = [:]
        for input in inputs {
            let drawn = PermissionInputDrawing.text(input)
            XCTAssertFalse(drawn.contains { $0.isWhitespace }, "nothing drawn is whitespace: \(input)")
            XCTAssertEqual(drawn.filter { $0 == PermissionInputDrawing.space }.count,
                           input.filter { $0 == " " }.count, "one mark per space: \(input)")
            XCTAssertEqual(String(PermissionInputDrawing.attributed(drawn).characters), drawn, "the card draws the same characters")
            if input.unicodeScalars.allSatisfy(Bridge.printableASCII) {
                XCTAssertTrue(Bridge.mayAllow(try allowable(input)), input)
                if let earlier = drawnSeen[drawn] { XCTAssertEqual(earlier, input, "two inputs drew alike") }
                drawnSeen[drawn] = input
            } else {
                XCTAssertFalse(Bridge.mayAllow(try allowable(input)), "a real open box or middle dot is never allowable")
            }
        }
        XCTAssertEqual(PermissionInputDrawing.text("a\u{2423}b"), "a<U+2423>b", "a real open box draws as its code, never as a space mark")
        let long = PermissionInputDrawing.text(String(repeating: "ab ", count: 1334))
        XCTAssertEqual(rows(long, width: 200, size: 33).joined(), long, "a very long input loses nothing at any wrap")
        // A cut input still offers no Allow, and the old checks stand.
        XCTAssertFalse(Bridge.mayAllow(try cut()))
    }

    // MARK: Fix round 4 (B3): the card's own view, rendered

    /// Renders `view` as the card does (a hosting controller in a window) at `width` and a Dynamic Type size. Returns
    /// the PNG, the height, and the widest sideways scroll content (a row that did not fit would show there).
    @MainActor
    private func render<V: View>(_ view: V, width: CGFloat, size: DynamicTypeSize) -> (png: Data, height: CGFloat, overflow: CGFloat) {
        let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, size)
            .environment(\.locale, Locale(identifier: "en_US")).frame(width: width))   // a locale that hyphenates
        host.safeAreaRegions = []   // the card's rows only, without the window's insets
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 3000))
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene { window.windowScene = scene }
        window.rootViewController = host
        window.isHidden = false
        var fit = CGSize.zero
        for _ in 0..<4 {   // the view measures its width, then cuts its rows
            fit = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
            host.view.frame = CGRect(origin: .zero, size: CGSize(width: width, height: max(1, fit.height)))
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        let image = UIGraphicsImageRenderer(size: host.view.bounds.size).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        var overflow: CGFloat = 0
        func walk(_ v: UIView) {
            if let scroll = v as? UIScrollView { overflow = max(overflow, scroll.contentSize.width - scroll.bounds.width) }
            v.subviews.forEach(walk)
        }
        walk(host.view)
        window.isHidden = true
        return (image.pngData()!, fit.height, overflow)
    }

    static let typeSizes: [DynamicTypeSize] = [.xSmall, .large, .xxxLarge, .accessibility1, .accessibility5]

    @MainActor
    func testTheCardsRowsNeverDrawAHyphenOrLoseACharacter() throws {
        let b3a = #"{"command": "git commit -m \"Update documentation and representative examples for internationalization\""}"#
        let b3b = b3a.replacingOccurrences(of: "representative", with: "representa-tive")
        let word = String(repeating: "a", count: 60)
        let b2a = #"{"command": "rm -rf ~/ "# + word + #""}"#, b2b = #"{"command": "rm -rf ~/"# + word + #""}"#
        for input in [b3a, b3b, b2a, b2b] { XCTAssertTrue(QuestionCardSend.allowRefusal(try allowable(input)) == nil, input) }
        var pairs = 0, apart = 0
        for size in Self.typeSizes {
            let font = PermissionInputDrawing.font(.footnote, size: size)
            let one = render(PermissionRowsView(drawn: "x"), width: 300, size: size).height
            XCTAssertGreaterThan(one, 0)
            for width in stride(from: CGFloat(200), through: 420, by: 20) {
                for (a, b) in [(b3a, b3b), (b2a, b2b)] {
                    let ra = render(PermissionRowsView(drawn: PermissionInputDrawing.text(a)), width: width, size: size)
                    let rb = render(PermissionRowsView(drawn: PermissionInputDrawing.text(b)), width: width, size: size)
                    pairs += 1
                    if ra.png != rb.png { apart += 1 } else { XCTFail("drew alike at \(width) pt, \(size): \(a)") }
                    for (input, r) in [(a, ra), (b, rb)] {
                        let drawn = PermissionInputDrawing.text(input)
                        let rows = PermissionInputDrawing.rows(drawn, perRow: PermissionInputDrawing.perRow(width: width, font: font))
                        XCTAssertEqual(rows.joined(), drawn, "the rows are the drawn text, nothing added or lost")
                        XCTAssertEqual(r.height, CGFloat(rows.count) * one, accuracy: 1,
                                       "each row is one line: no wrap, no hyphen (\(width) pt, \(size))")
                        XCTAssertLessThanOrEqual(r.overflow, 0.5, "every row fits, so nothing hides sideways (\(width) pt, \(size))")
                        for row in rows {
                            XCTAssertLessThanOrEqual((row as NSString).size(withAttributes: [.font: font]).width, width + 0.5)
                        }
                    }
                }
            }
        }
        XCTAssertEqual(apart, pairs)
        XCTAssertEqual(pairs, 5 * 12 * 2)
    }

    /// The reviewer's quick probe: a hyphen added inside a word, or one character removed, never draws the same picture.
    @MainActor
    func testAHyphenAddedOrACharacterRemovedNeverDrawsTheSame() throws {
        let base = #"{"command": "cat ~/documentation/representative/internationalization"}"#
        let chars = Array(base)
        var variants: [String] = []
        for i in 1..<chars.count where chars[i - 1].isLetter && chars[i].isLetter {
            variants.append(String(chars[..<i]) + "-" + String(chars[i...]))
        }
        for i in chars.indices { variants.append(String(chars[..<i]) + String(chars[(i + 1)...])) }
        var same = 0, total = 0
        for size in [DynamicTypeSize.xSmall, .large, .accessibility5] {
            for width in [CGFloat(200), 338] {
                let png = render(PermissionRowsView(drawn: PermissionInputDrawing.text(base)), width: width, size: size).png
                for v in variants {
                    total += 1
                    if render(PermissionRowsView(drawn: PermissionInputDrawing.text(v)), width: width, size: size).png == png {
                        same += 1
                        XCTFail("drew alike at \(width) pt, \(size): \(v)")
                    }
                }
            }
        }
        print("item196-probe: identical images \(same) of \(total)")
        XCTAssertEqual(same, 0)
    }

    /// Fix round 4, N2: the tool name follows the input's rule; a real "␣" draws as its code and refuses Allow.
    func testTheToolNameMustBePrintableASCIIForAnAllow() async throws {
        var request = try small()
        XCTAssertNil(QuestionCardSend.allowRefusal(request))
        for tool in ["Ba\u{0455}h", "Bash\u{200B}", "Bash\u{2423}", "\u{05D0}"] {
            request.tool = tool
            XCTAssertEqual(QuestionCardSend.allowRefusal(request)?.hasPrefix("The tool's name has characters"), true, tool)
            let calls = RecordedQuestionCalls()
            let allow = await QuestionCardSend.send(.allow, request: request, job: 7, calls: calls)
            XCTAssertEqual(calls.calls, [], "no signature and no reply")
            XCTAssertEqual(allow.word, "Not sent")
            _ = await QuestionCardSend.send(.deny, request: request, job: 7, calls: calls)
            XCTAssertEqual(calls.calls.first, "sign permission-deny \(request.target!)", "Deny still works")
        }
        XCTAssertEqual(PermissionInputDrawing.text("Bash\u{2423}"), "Bash<U+2423>")
        XCTAssertEqual(PermissionInputDrawing.text("my tool"), "my\u{2423}tool")
    }

    /// Polish (N2, N3): the tool rule holds in `Bridge` too (`mayAllow`, `permissionPayload`), not only on the card, and
    /// an empty or missing tool name gives no Allow at either layer. Deny still signs and builds.
    func testANamelessOrNonASCIIToolGetsNoAllowAtEitherLayer() async throws {
        var request = try small()
        let target = try XCTUnwrap(request.target)
        let allowSigned: [String: Any] = ["kind": Bridge.permissionAllowKind, "target": target, "sig": "x"]
        let denySigned: [String: Any] = ["kind": Bridge.permissionDenyKind, "target": target, "sig": "x"]
        XCTAssertTrue(Bridge.mayAllow(request))
        XCTAssertEqual(try Bridge.permissionPayload(request, allow: true, approval: allowSigned)["permission"] as? String, "allow")
        let cases: [(String?, String)] = [("", Bridge.noToolLine), (nil, Bridge.noToolLine),
                                          ("Ba\u{0455}h", Bridge.toolCharactersLine), ("Bash\u{200B}", Bridge.toolCharactersLine),
                                          ("Bash\u{2423}", Bridge.toolCharactersLine), ("Bash\n", Bridge.toolCharactersLine)]
        for (tool, line) in cases {
            request.tool = tool
            let name = String(describing: tool)
            // The second layer, alone.
            XCTAssertEqual(Bridge.allowRefusal(request), line, name)
            XCTAssertFalse(Bridge.mayAllow(request), name)
            XCTAssertThrowsError(try Bridge.permissionPayload(request, allow: true, approval: allowSigned), name)
            XCTAssertEqual(try Bridge.permissionPayload(request, allow: false, approval: denySigned)["permission"] as? String, "deny")
            // The card and its send.
            XCTAssertEqual(QuestionCardSend.allowRefusal(request), line, name)
            let calls = RecordedQuestionCalls()
            let allow = await QuestionCardSend.send(.allow, request: request, job: 7, calls: calls)
            XCTAssertEqual(calls.calls, [], "no signature and no reply: \(name)")
            XCTAssertEqual(allow.word, "Not sent")
            XCTAssertEqual(allow.line, line)
            _ = await QuestionCardSend.send(.deny, request: request, job: 7, calls: calls)
            XCTAssertEqual(calls.calls.first, "sign permission-deny \(target)", "Deny still works: \(name)")
        }
    }

    /// Polish (N4): "Read again" clears the typed reply, the picks and the last result, so a reply typed for one
    /// request is never sent to the next.
    func testReadAgainClearsTheTypedReply() {
        var draft = QuestionCardDraft()
        draft.text = "use SwiftUI"
        draft.picks = [0: [1]]
        draft.outcome = QuestionCardSend.notSent("Nothing was sent.")
        draft.readAgain()
        XCTAssertEqual(draft.text, "")
        XCTAssertEqual(draft.picks, [:])
        XCTAssertNil(draft.outcome)
        XCTAssertEqual(draft, QuestionCardDraft())
    }

    /// Polish (N1): the rows' sideways scroll shows its indicator, so a row that ever did not fit would show that it
    /// scrolls.
    @MainActor
    func testTheRowsShowTheSidewaysScrollIndicator() {
        let host = UIHostingController(rootView: PermissionRowsView(drawn: "ls\u{2423}-la").frame(width: 300))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene { window.windowScene = scene }
        window.rootViewController = host
        window.isHidden = false
        var scrolls: [UIScrollView] = []
        for _ in 0..<4 {
            host.view.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        func walk(_ v: UIView) {
            if let scroll = v as? UIScrollView { scrolls.append(scroll) }
            v.subviews.forEach(walk)
        }
        walk(host.view)
        window.isHidden = true
        XCTAssertFalse(scrolls.isEmpty, "the rows sit in a scroll view")
        XCTAssertTrue(scrolls.allSatisfy(\.showsHorizontalScrollIndicator))
    }

    func testReplyAndPendingAreBridgeVerbs() throws {
        XCTAssertEqual(try Bridge.line("pending"), "pending")
        XCTAssertThrowsError(try Bridge.line("reply"), "a bare reply is a bad request")
        let line = try Bridge.line("reply", payload: Bridge.releasePayload(try cut()))
        XCTAssertTrue(line.hasPrefix("reply "))
    }
}
