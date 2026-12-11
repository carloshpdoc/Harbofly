import XCTest
@testable import Harbofly

final class HibernationTests: XCTestCase {
    private var root: URL!
    private var store: URL!
    private var trashDir: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("hib-\(UUID().uuidString)")
        store = root.appendingPathComponent("store")
        trashDir = root.appendingPathComponent("trash")
        try fm.createDirectory(at: trashDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: root) }

    /// "Lixeira" de teste: move pra uma pasta, como o trashItem faria.
    private func trash(_ u: URL) throws {
        try fm.moveItem(at: u, to: trashDir.appendingPathComponent(UUID().uuidString))
    }

    /// node_modules falso: arquivos aninhados, oculto, vazio e symlink relativo.
    private func makeArtifact() throws -> URL {
        let nm = root.appendingPathComponent("Development/app/node_modules")
        try fm.createDirectory(at: nm.appendingPathComponent("pkg/lib"), withIntermediateDirectories: true)
        try fm.createDirectory(at: nm.appendingPathComponent(".bin"), withIntermediateDirectories: true)
        try Data("console.log(1)".utf8).write(to: nm.appendingPathComponent("pkg/lib/index.js"))
        try Data("{\"name\":\"pkg\"}".utf8).write(to: nm.appendingPathComponent("pkg/package.json"))
        try Data().write(to: nm.appendingPathComponent(".package-lock.json"))
        try fm.createSymbolicLink(atPath: nm.appendingPathComponent(".bin/pkg").path,
                                  withDestinationPath: "../pkg/lib/index.js")
        return nm
    }

    func testHibernateThenRestoreGivesBackTheSameTree() throws {
        let nm = try makeArtifact()
        let before = Hibernation.countFiles(nm)
        XCTAssertEqual(before?.files, 4)

        let r = try Hibernation.hibernate(nm, in: store, trash: trash)
        XCTAssertFalse(fm.fileExists(atPath: nm.path), "original vai pra Lixeira")
        XCTAssertTrue(fm.fileExists(atPath: r.archivePath))
        XCTAssertEqual(r.files, 4)
        XCTAssertEqual(Hibernation.records(in: store).map(\.id), [r.id])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: trashDir.path).count, 1)

        try Hibernation.restore(r, in: store, trash: trash)
        XCTAssertEqual(Hibernation.countFiles(nm)?.files, 4)
        XCTAssertEqual(try String(contentsOf: nm.appendingPathComponent("pkg/lib/index.js"), encoding: .utf8),
                       "console.log(1)")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: nm.appendingPathComponent(".bin/pkg").path),
                       "../pkg/lib/index.js", "symlink volta como symlink")
        XCTAssertFalse(fm.fileExists(atPath: r.archivePath), "zip vai pra Lixeira depois de conferido")
        XCTAssertTrue(Hibernation.records(in: store).isEmpty)
    }

    func testRestoreNeverOverwritesARecreatedFolder() throws {
        let nm = try makeArtifact()
        let r = try Hibernation.hibernate(nm, in: store, trash: trash)
        try fm.createDirectory(at: nm, withIntermediateDirectories: true)   // npm install recriou
        XCTAssertThrowsError(try Hibernation.restore(r, in: store, trash: trash)) {
            XCTAssertEqual($0 as? Hibernation.Failure, .destinationExists)
        }
        XCTAssertTrue(fm.fileExists(atPath: r.archivePath), "zip fica guardado")
    }

    func testFailedTrashKeepsTheOriginalAndDropsTheArchive() throws {
        let nm = try makeArtifact()
        struct Boom: Error {}
        XCTAssertThrowsError(try Hibernation.hibernate(nm, in: store, trash: { _ in throw Boom() }))
        XCTAssertEqual(Hibernation.countFiles(nm)?.files, 4, "original intacto")
        XCTAssertTrue(Hibernation.records(in: store).isEmpty)
        let leftovers = (try? fm.contentsOfDirectory(atPath: store.path))?.filter { $0.hasSuffix("zip") || $0.hasSuffix("partial") }
        XCTAssertEqual(leftovers ?? [], [])
    }

    func testRefusesSymlinksAndFiles() throws {
        let nm = try makeArtifact()
        let link = root.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: nm)
        XCTAssertThrowsError(try Hibernation.hibernate(link, in: store, trash: trash)) {
            XCTAssertEqual($0 as? Hibernation.Failure, .symlink)
        }
        XCTAssertThrowsError(try Hibernation.hibernate(nm.appendingPathComponent("pkg/package.json"),
                                                       in: store, trash: trash)) {
            XCTAssertEqual($0 as? Hibernation.Failure, .notADirectory)
        }
        XCTAssertEqual(Hibernation.countFiles(nm)?.files, 4)
    }

    func testUnreadableIndexAbortsBeforeTouchingTheOriginal() throws {
        let nm = try makeArtifact()
        try fm.createDirectory(at: store, withIntermediateDirectories: true)
        try Data("{corrompido".utf8).write(to: store.appendingPathComponent(Hibernation.indexName))
        XCTAssertThrowsError(try Hibernation.hibernate(nm, in: store, trash: trash))
        XCTAssertEqual(Hibernation.countFiles(nm)?.files, 4, "original intacto")
        XCTAssertEqual(try String(contentsOf: store.appendingPathComponent(Hibernation.indexName), encoding: .utf8),
                       "{corrompido", "índice não é sobrescrito")
    }

    func testUnreadableSubfolderIsNeverHibernated() throws {
        let nm = try makeArtifact()
        let locked = nm.appendingPathComponent("pkg/lib")
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        XCTAssertNil(Hibernation.countFiles(nm))
        XCTAssertThrowsError(try Hibernation.hibernate(nm, in: store, trash: trash)) {
            XCTAssertEqual($0 as? Hibernation.Failure, .unreadable)
        }
        XCTAssertTrue(fm.fileExists(atPath: nm.path))
    }

    func testRestoreLeavesNoTemporaryFolderAndRefusesBrokenSymlinkAtDestination() throws {
        let nm = try makeArtifact()
        let r = try Hibernation.hibernate(nm, in: store, trash: trash)
        try fm.createSymbolicLink(atPath: nm.path, withDestinationPath: "/nonexistent/target")
        XCTAssertThrowsError(try Hibernation.restore(r, in: store, trash: trash)) {
            XCTAssertEqual($0 as? Hibernation.Failure, .destinationExists)
        }
        try fm.removeItem(at: nm)   // o symlink de teste
        try Hibernation.restore(r, in: store, trash: trash)
        let leftovers = try fm.contentsOfDirectory(atPath: nm.deletingLastPathComponent().path)
            .filter { $0.hasPrefix(Hibernation.restoreTempPrefix) || $0 == "__MACOSX" }
        XCTAssertEqual(leftovers, [])
        XCTAssertEqual(Hibernation.countFiles(nm)?.files, 4)
    }

    func testArchiveListingIgnoresFoldersAndDittoMetadata() {
        let listing = "node_modules/\nnode_modules/a.js\n__MACOSX/node_modules/._a.js\nnode_modules/b/\nnode_modules/b/c\n"
        XCTAssertEqual(Hibernation.countArchiveEntries(listing), 2)
    }

    func testOnlyStaleSafeArtifactsUnderDevelopmentAreEligible() {
        let dev = URL(fileURLWithPath: "/Users/x/Development")
        func target(_ path: String, tier: Tier = .safe, stale: Int? = 120, unsaved: Bool = false) -> CleanTarget {
            var t = CleanTarget(url: URL(fileURLWithPath: path), label: "x", detailKey: \.devArtifact,
                                tier: tier, bytes: 1, staleDays: stale)
            t.unsavedWork = unsaved
            return t
        }
        XCTAssertTrue(Hibernation.eligible(target("/Users/x/Development/app/node_modules"), devRoot: dev))
        XCTAssertFalse(Hibernation.eligible(target("/Users/x/Development/app/node_modules", stale: 10), devRoot: dev))
        XCTAssertFalse(Hibernation.eligible(target("/Users/x/Development/app/node_modules", stale: nil), devRoot: dev))
        XCTAssertFalse(Hibernation.eligible(target("/Users/x/Development/app/node_modules", unsaved: true), devRoot: dev))
        XCTAssertFalse(Hibernation.eligible(target("/Users/x/Development/app/node_modules", tier: .caution), devRoot: dev))
        XCTAssertFalse(Hibernation.eligible(target("/Users/x/Development/app/src"), devRoot: dev))
        XCTAssertFalse(Hibernation.eligible(target("/Users/x/DevelopmentOld/app/node_modules"), devRoot: dev))
    }
}

/// Ciclo completo numa CÓPIA de uma pasta real (ex.: um node_modules clonado
/// com `cp -cR`). Só roda com HARBOFLY_HIBERNATION_REAL_DIR definido.
final class HibernationRealTreeTests: XCTestCase {
    func testRoundTripOnARealTreeCopy() throws {
        guard let path = ProcessInfo.processInfo.environment["HARBOFLY_HIBERNATION_REAL_DIR"] else {
            throw XCTSkip("defina HARBOFLY_HIBERNATION_REAL_DIR com uma cópia descartável")
        }
        let fm = FileManager.default
        let src = URL(fileURLWithPath: path)
        let work = src.deletingLastPathComponent()
        let store = work.appendingPathComponent("store"), trash = work.appendingPathComponent("trash")
        try fm.createDirectory(at: trash, withIntermediateDirectories: true)
        let move: (URL) throws -> Void = { try fm.moveItem(at: $0, to: trash.appendingPathComponent(UUID().uuidString)) }

        let before = try XCTUnwrap(Hibernation.countFiles(src))
        let t0 = Date()
        let r = try Hibernation.hibernate(src, in: store, trash: move)
        let t1 = Date()
        try Hibernation.restore(r, in: store, trash: move)
        let t2 = Date()
        let after = try XCTUnwrap(Hibernation.countFiles(src))
        print("REAL files=\(before.files) bytes=\(before.bytes) zip=\(r.archiveBytes) " +
              "hibernate=\(Int(t1.timeIntervalSince(t0)))s restore=\(Int(t2.timeIntervalSince(t1)))s after=\(after.files)")
        XCTAssertEqual(after.files, before.files)
    }
}
