import XCTest
@testable import Harbofly

final class WatchedFoldersTests: XCTestCase {
    private var tmp: URL!
    private let suite = "watched"
    private var d: UserDefaults!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("harbofly-watched-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp.appendingPathComponent("home/logs"), withIntermediateDirectories: true)
        d = TestDefaults.make(suite)
    }

    override func tearDownWithError() throws {
        TestDefaults.clear(d, suite)
        try FileManager.default.removeItem(at: tmp)
    }

    private var home: URL { tmp.appendingPathComponent("home") }

    func testRefusesHomeAncestorsFilesAndMissing() throws {
        let file = home.appendingPathComponent("a.txt")
        try Data("x".utf8).write(to: file)
        for u in [URL(fileURLWithPath: "/"), home, tmp!, file, home.appendingPathComponent("missing")] {
            XCTAssertEqual(WatchedFolders.add(u, home: home, defaults: d), .refused, u.path)
        }
        XCTAssertEqual(WatchedFolders.paths(d), [])
    }

    func testAddDuplicateAndRemoveForgetsHistory() {
        let logs = home.appendingPathComponent("logs")
        XCTAssertEqual(WatchedFolders.add(logs, home: home, defaults: d), .added)
        XCTAssertEqual(WatchedFolders.add(logs, home: home, defaults: d), .duplicate)
        WatchedFolders.record(logs.path, bytes: 10, now: 1_000_000, defaults: d)
        XCTAssertEqual(WatchedFolders.lastKnown(logs.path, defaults: d)?.bytes, 10)
        WatchedFolders.remove(logs.path, defaults: d)
        XCTAssertEqual(WatchedFolders.paths(d), [])
        XCTAssertNil(WatchedFolders.lastKnown(logs.path, defaults: d))
        // Medição que termina depois de parar de observar não ressuscita o histórico.
        WatchedFolders.record(logs.path, bytes: 20, now: 1_000_001, defaults: d)
        XCTAssertNil(WatchedFolders.lastKnown(logs.path, defaults: d))
    }

    func testLimit() throws {
        for i in 0...WatchedFolders.maxFolders {
            let u = home.appendingPathComponent("f\(i)")
            try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            XCTAssertEqual(WatchedFolders.add(u, home: home, defaults: d), i < WatchedFolders.maxFolders ? .added : .full)
        }
    }

    // Bug: as pastas são medidas em paralelo e o histórico é um dicionário só.
    func testParallelRecordsKeepEveryFolder() {
        let paths = (0..<WatchedFolders.maxFolders).map { "/x/\($0)" }
        d.set(paths, forKey: Prefs.watchedFolders)
        let defaults = Slots<UserDefaults>(count: 1)
        defaults.set(0, d)
        DispatchQueue.concurrentPerform(iterations: paths.count) { i in
            WatchedFolders.record(paths[i], bytes: Int64(i), now: 1_000_000, defaults: defaults.get(0)!)
        }
        for (i, p) in paths.enumerated() { XCTAssertEqual(WatchedFolders.lastKnown(p, defaults: d)?.bytes, Int64(i)) }
    }

    func testChangeComparesWithOldestOfTheWeek() {
        let day = 86_400.0, now = 100 * day, gb: Int64 = 1_000_000_000
        let s: [WatchedFolders.Sample] = [(now - 10 * day, 0), (now - 5 * day, gb), (now - day, 3 * gb)]
        let c = WatchedFolders.change(s, bytes: 4 * gb, now: now)
        XCTAssertEqual(c?.delta, 3 * gb)
        XCTAssertEqual(c?.days, 5)
        XCTAssertEqual(WatchedFolders.change(s, bytes: 0, now: now)?.delta, -gb)
        XCTAssertNil(WatchedFolders.change(s, bytes: gb + 1, now: now), "abaixo do mínimo")
        XCTAssertNil(WatchedFolders.change([(now - 60, 0)], bytes: gb, now: now), "menos de um dia")
    }

    func testOneSamplePerDayAndOldOnesDropped() {
        let day = 86_400.0, now = 100 * day + 5000
        let out = WatchedFolders.appending([(now - 40 * day, 1), (now - 2 * day, 2), (now - 100, 3)], bytes: 4, now: now)
        XCTAssertEqual(out.map(\.bytes), [2, 4])
    }

    func testWatchedIsReadOnlyAndSeparateFromOtherRows() {
        XCTAssertTrue(Tier.watched.isReadOnly)
        let url = home.appendingPathComponent("logs")
        let w = CleanTarget(url: url, detailKey: \.watchedDetail, tier: .watched, bytes: 1)
        let i = CleanTarget(url: url, detailKey: \.gitIgnoredDetail, tier: .info, bytes: 1)
        XCTAssertNotEqual(w.dedupeKey, i.dedupeKey)
        XCTAssertEqual(DiskScanner.stillWatched([w, i], paths: []).map(\.tier), [.info])
        XCTAssertTrue(MapKnowledge([w], home: "/nobody").entries.isEmpty)
    }

    func testOtherRowsCantTakeAWatchedFolder() {
        func row(_ p: String) -> CleanTarget { CleanTarget(url: URL(fileURLWithPath: p), detailKey: \.devArtifact, tier: .safe, bytes: 1) }
        let w = ["/x/wt/logs"]
        for p in ["/x/wt/logs", "/x/wt"] {
            XCTAssertTrue(WatchedFolders.blocksDelete(row(p), watched: w), p)
            XCTAssertTrue(WatchedFolders.blocksAutomatic(row(p), watched: w), p)
        }
        XCTAssertFalse(WatchedFolders.blocksDelete(row("/x/wt/logs/node_modules"), watched: w))
        XCTAssertTrue(WatchedFolders.blocksAutomatic(row("/x/wt/logs/node_modules"), watched: w))
        for p in ["/x/wt/logs2", "/x/w"] { XCTAssertFalse(WatchedFolders.blocksAutomatic(row(p), watched: w), p) }
        var gc = row("/x/wt"); gc.isGitGC = true
        XCTAssertFalse(WatchedFolders.blocksDelete(gc, watched: w))
    }

    /// O delete() real recusa a observada, mesmo pedida direto e em modo permanente.
    @MainActor func testDeleteRefusesWatchedAndGitIgnored() {
        let url = home.appendingPathComponent("logs")
        let scanner = DiskScanner()
        for tier in [Tier.watched, .info] {
            scanner.delete([CleanTarget(url: url, detailKey: \.watchedDetail, tier: tier, bytes: 1)], permanently: true)
            XCTAssertFalse(scanner.deleting)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }
}
