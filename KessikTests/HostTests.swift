import XCTest
@testable import Kessik

final class HostTests: XCTestCase {
    func testUnsetHostRoundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(Host.unset)
        XCTAssertEqual(try JSONDecoder().decode(Host.self, from: data), Host.unset)
    }

    func testHostKindDefaultsToBridgeForLegacyJSONAndRoundTripsDesk() throws {
        let legacyJSON = #"{"id":"0A1B2C3D-4E5F-6071-8293-A4B5C6D7E8F9","name":"Mac","hostname":"mac.tailnet.ts.net","port":22,"username":"owner","status":"unknown"}"#
        let legacy = try JSONDecoder().decode(Host.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(legacy.kind)
        XCTAssertEqual(legacy.effectiveKind, .bridge)
        XCTAssertFalse(legacy.isDesk)

        let desk = Host(
            name: "Desk Mac",
            hostname: "studio.example.ts.net",
            username: "owner",
            kind: .desk,
            deskProgram: "apps/server/bin/kessik-phone"
        )
        let encoded = try JSONEncoder().encode(desk)
        let decoded = try JSONDecoder().decode(Host.self, from: encoded)
        XCTAssertEqual(decoded, desk)
        XCTAssertEqual(decoded.effectiveKind, .desk)
        XCTAssertTrue(decoded.isDesk)
        XCTAssertEqual(decoded.customDeskProgram, "apps/server/bin/kessik-phone")
    }
}
