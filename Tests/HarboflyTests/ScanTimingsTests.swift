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

    func testStalledFlagsOnlyAStageRunningPastTheLimit() {
        let timings = ScanTimings()
        let now = Date()
        timings.begin("library", at: now.addingTimeInterval(-20))
        timings.begin("git_bloat", at: now.addingTimeInterval(-90))
        timings.begin("docker", at: now.addingTimeInterval(-70))
        // Lento-mas-andando (20 s) não dispara; o mais antigo acima do teto sim.
        XCTAssertEqual(timings.stalled(after: 60, now: now), "git_bloat")
        XCTAssertEqual(timings.stage, "git_bloat")
        timings.end("git_bloat", ms: 90_000, timedOut: false)
        XCTAssertEqual(timings.stalled(after: 60, now: now), "docker")
        timings.end("docker", ms: 70_000, timedOut: false)
        XCTAssertNil(timings.stalled(after: 60, now: now))
        XCTAssertEqual(timings.stage, "library")
    }

    func testProgressCountsFinishedStagesAgainstExpected() {
        let timings = ScanTimings()
        XCTAssertEqual(timings.progress.total, 0)
        timings.expect(3)
        timings.begin("a"); timings.begin("b")
        timings.end("a", ms: 5, timedOut: false)
        XCTAssertEqual(timings.progress.done, 1)
        XCTAssertEqual(timings.progress.total, 3)
        // Nunca mostra mais concluídas que o total.
        timings.end("b", ms: 5, timedOut: false)
        timings.end("c", ms: 5, timedOut: false)
        timings.end("d", ms: 5, timedOut: false)
        XCTAssertEqual(timings.progress.done, 4)
        XCTAssertEqual(timings.progress.total, 4)
        timings.expect(-1)
        XCTAssertEqual(timings.progress.total, 4)
    }
}
