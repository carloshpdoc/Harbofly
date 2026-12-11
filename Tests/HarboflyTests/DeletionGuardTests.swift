import XCTest
@testable import Harbofly

final class DeletionGuardTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("harbofly-guard-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func dir(_ path: String) throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func file(_ path: String) {
        FileManager.default.createFile(atPath: root.appendingPathComponent(path).path, contents: Data())
    }

    // Bug: uma worktree chamada `build` (".git" é arquivo) entrava como artifact
    // seguro e ia inteira pra Lixeira, com mudanças não commitadas dentro.
    func testWorktreeOrRepoNamedLikeAnArtifactIsNotABuildArtifact() throws {
        let worktree = try dir("repo/.claude/worktrees/build")
        file("repo/.claude/worktrees/build/.git")
        XCTAssertFalse(DiskScanner.isBuildArtifact(worktree))

        let nestedRepo = try dir("app/dist")
        file("app/package.json")
        _ = try dir("app/dist/.git")
        XCTAssertFalse(DiskScanner.isBuildArtifact(nestedRepo))
    }

    func testPlainBuildFoldersStillCount() throws {
        XCTAssertTrue(DiskScanner.isBuildArtifact(try dir("proj/build")))
        XCTAssertTrue(DiskScanner.isBuildArtifact(try dir("proj/node_modules")))
        let dist = try dir("web/dist")
        XCTAssertFalse(DiskScanner.isBuildArtifact(dist))   // sem package.json
        file("web/package.json")
        XCTAssertTrue(DiskScanner.isBuildArtifact(dist))
        XCTAssertFalse(DiskScanner.isBuildArtifact(try dir("proj/src")))
    }

    // Bug: limpar enquanto um scan atrasado ainda rodava fazia a reconciliação
    // dele repor os itens apagados. A limpeza agora invalida esse scan.
    func testCleaningAbandonsAnInFlightScan() {
        let scanner = DiskScanner(autoTriggers: false)
        scanner.scanProgress = (12, 20)          // watchdog liberou a UI, scan segue
        let gen = scanner.scanGeneration
        XCTAssertTrue(scanner.abandonInFlightScan())   // delete() reescaneia no fim
        XCTAssertNotEqual(scanner.scanGeneration, gen)
        XCTAssertNil(scanner.scanProgress)
        XCTAssertFalse(scanner.scanning)
    }

    func testCleaningWithNoScanRunningKeepsTheGeneration() {
        let scanner = DiskScanner(autoTriggers: false)
        let gen = scanner.scanGeneration
        XCTAssertFalse(scanner.abandonInFlightScan())
        XCTAssertEqual(scanner.scanGeneration, gen)
    }
}
