import XCTest
@testable import Harbofly

final class GitIgnoredTests: XCTestCase {
    private var tmp: URL!
    private let gb: Int64 = 1_000_000_000

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("harbofly-ignored-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: tmp) }

    private func write(_ rel: String, _ text: String = "x") throws {
        let u = tmp.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: u)
    }
    private func git(_ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", tmp.appendingPathComponent("proj").path] + args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0, args.joined(separator: " "))
    }

    /// Repo de verdade: ignora `logs/`, com nome acentuado, build conhecido, pasta
    /// não ignorada e pasta ignorada que tem um arquivo versionado dentro.
    func testRealRepo() throws {
        try write("proj/.gitignore", "logs/\nsaída nova/\nnode_modules/\nmixed/\n")
        for f in ["logs/jobs/a.m4s", "saída nova/b", "node_modules/p/i.js", "src/novo.txt", "mixed/keep.txt", "mixed/out/c"] {
            try write("proj/" + f)
        }
        try git(["init", "-q"])
        try git(["add", "-f", "mixed/keep.txt"])
        let repos = DiskScanner.gitRepos(in: [tmp])
        XCTAssertEqual(repos.map(\.lastPathComponent), ["proj"])
        let dirs = try XCTUnwrap(DiskScanner.ignoredDirectories(in: repos[0]))
        let names = Set(DiskScanner.gitIgnoredCandidates(dirs, excluded: []).map {
            String($0.path.dropFirst(repos[0].path.count + 1)).precomposedStringWithCanonicalMapping
        })
        XCTAssertTrue(names.isSuperset(of: ["logs", "saída nova"]), "\(names)")
        XCTAssertTrue(names.isDisjoint(with: ["node_modules", "src", "mixed"]), "\(names)")
        // Pasta de projeto tirada da busca: nada dela entra.
        XCTAssertEqual(DiskScanner.gitRepos(in: [tmp], excluded: [repos[0].path]), [])
    }

    /// `git status` fica limpo e o `worktree remove` levaria a pasta sem Lixeira.
    func testIgnoredDataInCleanWorktreeIsAReasonToRefuse() throws {
        try write("proj/.gitignore", "data/\nnode_modules/\n")
        try write("proj/data/a", String(repeating: "x", count: 100_000))
        try write("proj/node_modules/p/i.js", String(repeating: "x", count: 900_000))
        try git(["init", "-q"])
        let repo = tmp.appendingPathComponent("proj")
        XCTAssertTrue(try XCTUnwrap(DiskScanner.ignoredDataPending(repo, minBytes: 50_000)).contains("data"))
        XCTAssertNil(DiskScanner.ignoredDataPending(repo, minBytes: 500_000), "build conhecido não conta")
        XCTAssertNotNil(DiskScanner.ignoredDataPending(tmp), "git falhou: recusa")
    }

    func testMapDoesNotSubtractTwice() {
        let k = MapKnowledge([t("/r/logs", .info, 6 * gb, ignored: true), t("/r/logs/.venv", .safe, 4 * gb)], home: "/nobody")
        XCTAssertEqual(k.inside("/r")[.info], 6 * gb)
        XCTAssertEqual(k.inside("/r")[.safe], 4 * gb)
    }

    func testNotARepoGivesNil() { XCTAssertNil(DiskScanner.ignoredDirectories(in: tmp)) }

    func testParseKeepsOnlyFoldersAndOutermost() {
        let repo = URL(fileURLWithPath: "/r")
        let dirs = DiskScanner.parseIgnored(Data("a/\0a/b/\0big.zip\0ab/\0".utf8), repo: repo)
        XCTAssertEqual(dirs.map(\.path), ["/r/a", "/r/a/b", "/r/ab"])
        XCTAssertEqual(DiskScanner.outermost(dirs).map(\.path), ["/r/a", "/r/ab"])
    }

    private func t(_ path: String, _ tier: Tier, _ bytes: Int64, ignored: Bool = false) -> CleanTarget {
        var t = CleanTarget(url: URL(fileURLWithPath: path), detailKey: \.gitIgnoredDetail, tier: tier, bytes: bytes)
        t.isGitIgnored = ignored
        return t
    }

    func testReconcileNeverCountsTwice() {
        let out = DiskScanner.reconcileGitIgnored([
            t("/r/logs", .info, 10 * gb, ignored: true),
            t("/r/logs/wt", .info, 4 * gb), t("/r/logs/wt/.build", .safe, 3 * gb),   // aninhados: conta só o de fora
            t("/r/small", .info, 2 * gb, ignored: true), t("/r/small/.venv", .safe, 3 * gb / 2),
            t("/wt", .info, 9 * gb), t("/wt/out", .info, 5 * gb, ignored: true),
            t("/r", .watched, 50 * gb), t("/r/logs/x", .watched, 9 * gb),   // observada não interfere
        ])
        let ignored = out.filter(\.isGitIgnored)
        XCTAssertEqual(ignored.map(\.url.path), ["/r/logs"])
        XCTAssertEqual(ignored.first?.bytes, 6 * gb)
        XCTAssertEqual(out.count, 7)
    }

    // Bug (visto na máquina real em 2026-12-21): o purgeável usa a home como
    // endereço e o `git gc` usa a raiz do repo, e os 48 GB de `logs/` sumiam da
    // lista como se já estivessem dentro deles.
    func testRowsWhoseAddressIsNotWhatTheyMeasureDontHideIt() {
        var gc = t("/u/me/dev/proj", .safe, gb); gc.isGitGC = true
        var prune = t("/u/me/dev/proj", .caution, 0); prune.isWorktree = true; prune.worktreePrune = true
        var docker = t("/u/me/dev", .caution, gb); docker.isDocker = true
        let out = DiskScanner.reconcileGitIgnored(
            [t("/u/me", .info, 3 * gb), gc, prune, docker, t("/u/me/dev/proj/logs", .info, 48 * gb, ignored: true)],
            home: "/u/me")
        XCTAssertEqual(out.filter(\.isGitIgnored).map(\.bytes), [48 * gb])
    }

    func testCategoriesNeverCarryFolderNames() {
        for c in ["git_ignored", "watched"] { XCTAssertEqual(AnalyticsCategory.sanitize(c), c) }
    }
}
