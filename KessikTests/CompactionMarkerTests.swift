import XCTest
@testable import Kessik

/// Item 129: where the compaction marker goes, when it hides, and how the records decode.
final class CompactionMarkerTests: XCTestCase {
    typealias C = Assistant.Compaction

    static func rec(_ id: Int, last: Int, chars: Int = 100, tainted: Bool = false, final: Bool = true) -> C {
        C(id: id, conv: 1, topic: id, first: 1, last: last, final: final, tainted: tainted, chars: chars)
    }

    static func msg(_ id: Int, role: String = "assistant", tainted: Bool? = false) -> Assistant.Message {
        Assistant.Message(id: id, role: role, text: "m\(id)", createdAt: "", tainted: tainted)
    }

    let ids = Array(1...40)

    // MARK: placement

    /// The hardest case: several ended topics, one tainted by mail, a running record newest.
    func testOnlyTheNewestRecordDrawsAMarker() {
        let records = [Self.rec(4, last: 38, final: false), Self.rec(3, last: 30), Self.rec(2, last: 20, tainted: true), Self.rec(1, last: 10)]
        let p = CompactionMarker.placement(records: records, openTopicClean: true, messageIDs: ids)
        XCTAssertEqual(p?.record.id, 4)
        XCTAssertEqual(p?.afterMessage, 38)
    }

    func testNewestIsByIdNotByListOrder() {
        let records = [Self.rec(1, last: 10), Self.rec(3, last: 30), Self.rec(2, last: 20)]
        XCTAssertEqual(CompactionMarker.placement(records: records, openTopicClean: true, messageIDs: ids)?.afterMessage, 30)
    }

    func testARunningRecordMovesItsMarkerWhenFetchedAgain() {
        let before = [Self.rec(4, last: 30, final: false)]
        let after = [Self.rec(4, last: 36, final: false)]
        XCTAssertEqual(CompactionMarker.placement(records: before, openTopicClean: true, messageIDs: ids)?.afterMessage, 30)
        XCTAssertEqual(CompactionMarker.placement(records: after, openTopicClean: true, messageIDs: ids)?.afterMessage, 36)
    }

    func testNoRecordsNoMarker() {
        XCTAssertNil(CompactionMarker.placement(records: [], openTopicClean: true, messageIDs: ids))
    }

    func testZeroCharsHidesAndDoesNotFallBackToAnOlderRecord() {
        let records = [Self.rec(2, last: 30, chars: 0), Self.rec(1, last: 10)]
        XCTAssertNil(CompactionMarker.placement(records: records, openTopicClean: true, messageIDs: ids))
    }

    func testTaintedNewestHidesWhenTheOpenTopicIsClean() {
        let records = [Self.rec(2, last: 30, tainted: true), Self.rec(1, last: 10)]
        XCTAssertNil(CompactionMarker.placement(records: records, openTopicClean: true, messageIDs: ids))
    }

    func testTaintedNewestShowsWhenTheOpenTopicIsTainted() {
        let records = [Self.rec(2, last: 30, tainted: true)]
        XCTAssertEqual(CompactionMarker.placement(records: records, openTopicClean: false, messageIDs: ids)?.afterMessage, 30)
    }

    func testACleanRecordShowsInACleanTopic() {
        XCTAssertNotNil(CompactionMarker.placement(records: [Self.rec(1, last: 30)], openTopicClean: true, messageIDs: ids))
    }

    func testMarkerHidesWhenItsMessageIsAboveOrBeyondTheLoadedPage() {
        let loaded = Array(21...40)
        XCTAssertNil(CompactionMarker.placement(records: [Self.rec(1, last: 10)], openTopicClean: true, messageIDs: loaded))
        XCTAssertNil(CompactionMarker.placement(records: [Self.rec(1, last: 41)], openTopicClean: true, messageIDs: loaded))
        XCTAssertNil(CompactionMarker.placement(records: [Self.rec(1, last: 5)], openTopicClean: true, messageIDs: []))
    }

    func testAGapInTheIdsPlacesTheMarkerBelowTheClosestMessageAtOrBeforeLast() {
        XCTAssertEqual(CompactionMarker.placement(records: [Self.rec(1, last: 12)], openTopicClean: true,
                                                  messageIDs: [10, 11, 13, 14])?.afterMessage, 11)
    }

    func testNoCountOfMessagesIsDrawn() {
        XCTAssertEqual(CompactionMarker.line, "The agent keeps a summary of the messages above")
        XCTAssertFalse(CompactionMarker.line.contains(where: \.isNumber))
    }

    func testOpenTopicCleanReadsTheNewestMessageOfThePeople() {
        XCTAssertTrue(CompactionMarker.openTopicClean([Self.msg(1, tainted: true), Self.msg(2, tainted: false)]))
        XCTAssertFalse(CompactionMarker.openTopicClean([Self.msg(1, tainted: false), Self.msg(2, tainted: true)]))
        XCTAssertFalse(CompactionMarker.openTopicClean([Self.msg(1, tainted: nil)]))
        XCTAssertFalse(CompactionMarker.openTopicClean([]))
        // A notice at the end does not decide the topic.
        XCTAssertTrue(CompactionMarker.openTopicClean([Self.msg(1, tainted: false), Self.msg(2, role: "notice", tainted: true)]))
    }

    func testSheetListsKeptRecordsNewestFirst() {
        let list = CompactionMarker.sheetRecords([Self.rec(1, last: 1), Self.rec(3, last: 3, chars: 0), Self.rec(2, last: 2)])
        XCTAssertEqual(list.map(\.id), [2, 1])
    }

    // MARK: rows

    func testSeveralRecordsMarkAtMostOneRow() {
        let records = [Self.rec(4, last: 38, final: false), Self.rec(3, last: 30), Self.rec(2, last: 20, tainted: true), Self.rec(1, last: 10)]
        let rows = CompactionMarker.markedRows(records: records, openTopicClean: true, messageIDs: ids, rowIDs: ids)
        XCTAssertEqual(rows, [38])
    }

    func testAGroupedRowHoldingLastGetsTheMarker() {
        // Messages 10 to 13 are one row with id 13; the marker's message is 11.
        let rows = CompactionMarker.markedRows(records: [Self.rec(1, last: 11)], openTopicClean: true,
                                               messageIDs: [9, 10, 11, 12, 13, 14], rowIDs: [9, 13, 14])
        XCTAssertEqual(rows, [13])
    }

    func testHiddenRecordsMarkNoRow() {
        XCTAssertEqual(CompactionMarker.markedRows(records: [Self.rec(1, last: 5, chars: 0)], openTopicClean: true, messageIDs: ids, rowIDs: ids), [])
        XCTAssertEqual(CompactionMarker.markedRows(records: [Self.rec(1, last: 5, tainted: true)], openTopicClean: true, messageIDs: ids, rowIDs: ids), [])
    }

    // MARK: decoding

    func testDecodesARecordWithUnknownFields() throws {
        let json = #"""
        {"compactions": [
          {"id": 7, "conv": 3, "topic": 2, "first": 5, "last": 40, "final": false, "tainted": true, "chars": 812,
           "created_at": "2026-12-10T10:00:00-05:00", "updated_at": "2026-12-10T11:00:00-05:00", "model": "x", "extra": {"a": [1]}},
          {"id": "bad"},
          {"id": 6, "conv": 3, "topic": null, "first": null, "last": 20, "final": true, "tainted": false, "chars": 0,
           "created_at": "", "updated_at": ""}
        ]}
        """#
        let reply = try Assistant.decoder().decode(AssistantReply.Compactions.self, from: Data(json.utf8))
        XCTAssertEqual(reply.compactions.map(\.id), [7, 6])
        let first = reply.compactions[0]
        XCTAssertEqual(first.last, 40)
        XCTAssertEqual(first.final, false)
        XCTAssertTrue(first.tainted)
        XCTAssertEqual(first.chars, 812)
        XCTAssertEqual(first.updatedAt, "2026-12-10T11:00:00-05:00")
        XCTAssertNil(first.text)
        XCTAssertNil(reply.compactions[1].topic)
    }

    func testMissingTaintReadsAsTainted() throws {
        let json = #"{"compactions": [{"id": 1, "conv": 1, "last": 4, "chars": 10}]}"#
        XCTAssertTrue(try Assistant.decoder().decode(AssistantReply.Compactions.self, from: Data(json.utf8)).compactions[0].tainted)
    }

    func testDecodesOneRecordWithText() throws {
        let wrapped = #"{"compaction": {"id": 7, "conv": 3, "first": 1, "last": 9, "final": true, "tainted": false, "chars": 5, "text": "Hello", "future": 1}}"#
        XCTAssertEqual(try Assistant.decoder().decode(AssistantReply.OneCompaction.self, from: Data(wrapped.utf8)).compaction.text, "Hello")
        let bare = #"{"id": 7, "conv": 3, "last": 9, "chars": 5, "text": "Hello"}"#
        XCTAssertEqual(try Assistant.decoder().decode(AssistantReply.OneCompaction.self, from: Data(bare.utf8)).compaction.text, "Hello")
    }

    func testTheVerbsAreKnownAndBuildLines() throws {
        XCTAssertEqual(try AssistantRequest.line("compactions", [3]), "compactions 3")
        XCTAssertEqual(try AssistantRequest.line("compaction", [7]), "compaction 7")
    }
}
