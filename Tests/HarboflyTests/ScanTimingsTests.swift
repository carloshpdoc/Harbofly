import XCTest
@testable import Harbofly

final class ScanTimingsTests: XCTestCase {
    func testSlowestOrdersByDurationAndKeepsRunOrderOnTies() {
        let t: [(name: String, ms: Int)] = [("a", 100), ("b", 900), ("c", 400), ("d", 900)]
        let top = ScanTimings.slowest(t, 3)
        XCTAssertEqual(top.map(\.name), ["b", "d", "c"])
        XCTAssertEqual(top.map(\.ms), [900, 900, 400])
    }

    func testSlowestHandlesShortAndInvalidCounts() {
        XCTAssertEqual(ScanTimings.slowest([("a", 1)], 2).map(\.name), ["a"])
        XCTAssertTrue(ScanTimings.slowest([("a", 1)], -1).isEmpty)
        XCTAssertTrue(ScanTimings.slowest([], 2).isEmpty)
    }

    func testStageAndTimeoutsTrackTheRunningScanner() {
        let timings = ScanTimings()
        timings.begin("development")
        XCTAssertEqual(timings.stage, "development")
        timings.end("development", ms: 1200, timedOut: false)
        XCTAssertEqual(timings.stage, "")
        timings.begin("app_support")
        timings.end("app_support", ms: 8000, timedOut: true)
        XCTAssertEqual(timings.boundedTimeouts, 1)
        XCTAssertEqual(timings.slowest(1).first?.name, "app_support")
    }

    func testConcurrentWritesAndReadsDoNotLoseEntries() {
        let timings = ScanTimings()
        DispatchQueue.concurrentPerform(iterations: 200) { i in
            timings.begin("s\(i)")
            _ = timings.stage
            timings.end("s\(i)", ms: i, timedOut: i % 10 == 0)
        }
        XCTAssertEqual(timings.slowest(500).count, 200)
        XCTAssertEqual(timings.boundedTimeouts, 20)
    }
}
