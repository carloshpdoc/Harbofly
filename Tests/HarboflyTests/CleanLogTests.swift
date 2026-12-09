import XCTest
@testable import Harbofly

final class CleanLogTests: XCTestCase {
    private var suite: String!
    private var d: UserDefaults!

    override func setUpWithError() throws {
        suite = "harbofly-tests-\(UUID().uuidString)"
        d = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDownWithError() throws {
        d.removePersistentDomain(forName: suite)
    }

    func testRecordStoresIdSourceAndTopCategories() {
        let cats: [String: Int64] = ["a": 1, "b": 6, "c": 5, "d": 4, "e": 3, "f": 2]
        CleanLog.record(bytes: 21, count: 6, byCategory: cats, source: .quick, now: 100, defaults: d)
        let e = CleanLog.entries(defaults: d)
        XCTAssertEqual(e.count, 1)
        XCTAssertEqual(e[0].source, .quick)
        XCTAssertEqual(e[0].ts, 100)
        XCTAssertFalse(e[0].id.isEmpty)
        XCTAssertEqual(Set(e[0].cats.keys), ["b", "c", "d", "e", "f"], "só as 5 maiores")
        XCTAssertEqual(d.integer(forKey: Prefs.totalFreedBytes), 21)
    }

    func testZeroBytesIsNotRecorded() {
        CleanLog.record(bytes: 0, count: 3, byCategory: [:], source: .manual, defaults: d)
        XCTAssertTrue(CleanLog.entries(defaults: d).isEmpty)
        XCTAssertEqual(d.integer(forKey: Prefs.totalFreedBytes), 0)
    }

    func testLegacyEntryWithoutIdOrSourceGetsStableDefaults() {
        d.set([["ts": 1_700_000_000.5, "bytes": 10.0, "count": 2, "cats": ["DerivedData": 10.0]]],
              forKey: Prefs.cleanHistory)
        let a = CleanLog.entries(defaults: d), b = CleanLog.entries(defaults: d)
        XCTAssertEqual(a.first?.source, .manual)
        XCTAssertEqual(a.first?.id, CleanLog.legacyID(ts: 1_700_000_000.5))
        XCTAssertEqual(a, b, "id derivado é estável entre leituras")
    }

    func testIdsAreUniqueAndNewestFirst() {
        CleanLog.record(bytes: 1, count: 1, byCategory: ["x": 1], source: .auto, now: 1, defaults: d)
        CleanLog.record(bytes: 2, count: 1, byCategory: ["x": 2], source: .cli, now: 2, defaults: d)
        let e = CleanLog.entries(defaults: d)
        XCTAssertEqual(e.map(\.ts), [2, 1])
        XCTAssertEqual(e.map(\.source), [.cli, .auto])
        XCTAssertNotEqual(e[0].id, e[1].id)
    }

    func testHistoryIsCapped() {
        for i in 0..<(CleanLog.maxEntries + 5) {
            CleanLog.record(bytes: 1, count: 1, byCategory: [:], source: .manual, now: Double(i), defaults: d)
        }
        XCTAssertEqual(CleanLog.entries(defaults: d).count, CleanLog.maxEntries)
    }

    func testScanLogKeepsAtMostOnePerHour() {
        ScanLog.record(now: 0, defaults: d)
        ScanLog.record(now: 1_800, defaults: d)          // meia hora depois: ignora
        ScanLog.record(now: ScanLog.minInterval, defaults: d)
        XCTAssertEqual(ScanLog.timestamps(defaults: d), [ScanLog.minInterval, 0])
    }
}
