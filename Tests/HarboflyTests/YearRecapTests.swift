import XCTest
@testable import Harbofly

final class YearRecapTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func ts(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Double {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!.timeIntervalSince1970
    }

    private func entry(_ t: Double, _ bytes: Int64, _ cats: [String: Int64],
                       _ src: CleanSource = .manual) -> CleanLog.Entry {
        CleanLog.Entry(id: UUID().uuidString, ts: t, bytes: bytes, count: 1, cats: cats, source: src)
    }

    func testNoCleanupsInYearReturnsNil() {
        let e = [entry(ts(2025, 6, 1), 10, ["x": 10])]
        XCTAssertNil(YearRecap.compute(year: 2026, entries: e, scans: [], calendar: cal))
    }

    func testAggregatesOnlyTheRequestedYear() throws {
        let e = [
            entry(ts(2025, 12, 31), 999, ["DerivedData": 999]),                 // ano anterior
            entry(ts(2026, 3, 2, 9), 100, ["DerivedData": 100]),
            entry(ts(2026, 3, 2, 21), 50, ["node_modules": 50]),               // mesmo dia
            entry(ts(2026, 9, 10, 22), 300, ["DerivedData": 300], .auto),
        ]
        let r = try XCTUnwrap(YearRecap.compute(year: 2026, entries: e, scans: [], calendar: cal))
        XCTAssertEqual(r.totalBytes, 450)
        XCTAssertEqual(r.cleanCount, 3)
        XCTAssertEqual(r.activeDays, 2)
        XCTAssertEqual(r.biggestBytes, 300)
        XCTAssertEqual(r.biggestTs, ts(2026, 9, 10, 22))
        XCTAssertEqual(r.topCategory, "DerivedData")
        XCTAssertEqual(r.topCategoryBytes, 400)
        XCTAssertEqual(r.topMonth, 9)
        XCTAssertEqual(r.autoCount, 1)
        XCTAssertEqual(r.autoBytes, 300)
        XCTAssertEqual(r.firstTs, ts(2026, 3, 2, 9))
        XCTAssertEqual(r.profile, .apple)
    }

    func testWhenUsesScansAndCleanups() throws {
        // 2026-12-01 é terça (weekday 3). Três aberturas à noite numa terça.
        let e = [entry(ts(2026, 12, 1, 20), 10, ["x": 10])]
        let scans = [ts(2026, 12, 1, 19), ts(2026, 12, 8, 21), ts(2026, 12, 5, 9)]
        let r = try XCTUnwrap(YearRecap.compute(year: 2026, entries: e, scans: scans, calendar: cal))
        XCTAssertEqual(r.topWeekday, 3)
        XCTAssertEqual(r.topHourBucket, .evening)
    }

    func testProfileNeedsMeaningfulShare() {
        XCTAssertEqual(YearRecap.profile(byCategory: ["node_modules": 30, "other": 70], total: 100), .web)
        XCTAssertEqual(YearRecap.profile(byCategory: ["node_modules": 10, "other": 90], total: 100), .general)
        XCTAssertEqual(YearRecap.profile(byCategory: ["ClaudeCode": 60, "DerivedData": 40], total: 100), .ai)
        XCTAssertEqual(YearRecap.profile(byCategory: [:], total: 0), .general)
    }

    func testHourBuckets() {
        XCTAssertEqual(YearRecap.bucket(hour: 4), .night)
        XCTAssertEqual(YearRecap.bucket(hour: 5), .morning)
        XCTAssertEqual(YearRecap.bucket(hour: 12), .afternoon)
        XCTAssertEqual(YearRecap.bucket(hour: 18), .evening)
        XCTAssertEqual(YearRecap.bucket(hour: 23), .night)
    }

    func testSeasonAndPromptWindow() {
        func d(_ y: Int, _ m: Int, _ day: Int) -> Date { Date(timeIntervalSince1970: ts(y, m, day)) }
        XCTAssertEqual(YearRecap.seasonYear(now: d(2026, 12, 1), calendar: cal), 2026)
        XCTAssertEqual(YearRecap.seasonYear(now: d(2027, 1, 20), calendar: cal), 2026)
        XCTAssertNil(YearRecap.seasonYear(now: d(2027, 2, 1), calendar: cal))
        XCTAssertFalse(YearRecap.promptDue(now: d(2026, 12, 14), calendar: cal))
        XCTAssertTrue(YearRecap.promptDue(now: d(2026, 12, 15), calendar: cal))
        XCTAssertTrue(YearRecap.promptDue(now: d(2027, 1, 31), calendar: cal))
        XCTAssertFalse(YearRecap.promptDue(now: d(2027, 2, 1), calendar: cal))
    }
}
