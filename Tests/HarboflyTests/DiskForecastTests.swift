import XCTest
@testable import Harbofly

final class DiskForecastTests: XCTestCase {
    private let gb: Int64 = 1_000_000_000
    private let day = 86_400.0
    private let now = 2_000_000_000.0

    /// Amostras a cada 6 h por `days` dias, com o livre dado por `free(dia)`.
    private func series(days: Int, total: Int64 = 1_000_000_000_000,
                        free: (Double) -> Int64) -> [DiskForecast.Sample] {
        stride(from: 0.0, through: Double(days), by: 0.25).map { d in
            DiskForecast.Sample(ts: now - Double(days) * day + d * day, free: free(d), total: total)
        }
    }

    func testCollectsBeforeTwoWeeksOfHistory() {
        let s = series(days: 5) { _ in 300 * self.gb }
        XCTAssertEqual(DiskForecast.forecast(s, threshold: 0.1, now: now), .collecting(daysLeft: 9))
        XCTAssertEqual(DiskForecast.forecast([], threshold: 0.1, now: now), .collecting(daysLeft: 14))
    }

    func testSteadyFillPredictsDaysToTheAlertLimit() {
        // 1 TB, perde 2 GB/dia, termina com 300 GB livres; limite = 100 GB → ~100 dias.
        let s = series(days: 30) { d in 360 * self.gb - Int64(d * 2) * self.gb }
        guard case .filling(let days, let perWeek) = DiskForecast.forecast(s, threshold: 0.1, now: now) else {
            return XCTFail("esperava previsão")
        }
        XCTAssertEqual(Double(days), 100, accuracy: 2)
        XCTAssertEqual(Double(perWeek) / Double(gb), 14, accuracy: 0.5)
    }

    // Uma limpeza grande no meio (degrau pra cima) não pode virar "esvaziando".
    func testOneBigCleanupDoesNotHideTheTrend() {
        let s = series(days: 30) { d in
            let base = 400 * self.gb - Int64(d * 3) * self.gb
            return d >= 20 ? base + 60 * self.gb : base
        }
        guard case .filling(_, let perWeek) = DiskForecast.forecast(s, threshold: 0.1, now: now) else {
            return XCTFail("esperava previsão")
        }
        XCTAssertEqual(Double(perWeek) / Double(gb), 21, accuracy: 3)
    }

    func testFlatOrGrowingFreeSpaceIsStable() {
        let flat = series(days: 20) { _ in 300 * self.gb }
        XCTAssertEqual(DiskForecast.forecast(flat, threshold: 0.1, now: now), .stable)
        let growing = series(days: 20) { d in 300 * self.gb + Int64(d) * self.gb }
        XCTAssertEqual(DiskForecast.forecast(growing, threshold: 0.1, now: now), .stable)
    }

    func testVerySlowFillBeyondAYearIsStable() {
        // 0,1 GB/dia com 500 GB acima do limite = ~13 anos.
        let s = series(days: 30) { d in 600 * self.gb - Int64(d * 0.1 * Double(self.gb)) }
        XCTAssertEqual(DiskForecast.forecast(s, threshold: 0.1, now: now), .stable)
    }

    func testAlreadyBelowTheLimitDefersToTheLowSpaceAlert() {
        let s = series(days: 20) { _ in 50 * self.gb }
        XCTAssertEqual(DiskForecast.forecast(s, threshold: 0.1, now: now), .belowThreshold)
    }

    func testRecordKeepsOneSampleEverySixHoursAndRejectsBadInput() {
        let d = TestDefaults.make("forecast")
        defer { TestDefaults.clear(d, "forecast") }
        DiskForecast.record(free: 10, total: 100, now: 1_000, defaults: d)
        DiskForecast.record(free: 9, total: 100, now: 1_000 + 3_600, defaults: d)        // < 6 h: ignora
        DiskForecast.record(free: 8, total: 100, now: 1_000 + 21_600, defaults: d)
        DiskForecast.record(free: 200, total: 100, now: 1_000 + 50_000, defaults: d)     // livre > total
        DiskForecast.record(free: 5, total: 0, now: 1_000 + 60_000, defaults: d)
        XCTAssertEqual(DiskForecast.samples(defaults: d).map(\.free), [8, 10])
    }

    func testNotifiesOnlyUnderTwoWeeksAndAtMostWeekly() {
        let d = TestDefaults.make("forecast")
        defer { TestDefaults.clear(d, "forecast") }
        let soon = DiskForecast.Result.filling(days: 10, bytesPerWeek: gb)
        XCTAssertFalse(DiskForecast.shouldNotify(.filling(days: 30, bytesPerWeek: gb), now: now, defaults: d))
        XCTAssertFalse(DiskForecast.shouldNotify(.stable, now: now, defaults: d))
        XCTAssertTrue(DiskForecast.shouldNotify(soon, now: now, defaults: d))
        XCTAssertFalse(DiskForecast.shouldNotify(soon, now: now + 3 * day, defaults: d))
        XCTAssertTrue(DiskForecast.shouldNotify(soon, now: now + 8 * day, defaults: d))
    }
}
