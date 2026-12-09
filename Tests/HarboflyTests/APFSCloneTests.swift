import XCTest
import Darwin
@testable import Harbofly

final class APFSCloneTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("harbofly-clone-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try XCTSkipUnless(APFSClone.isAPFS(dir), "diretório temporário não está em APFS")
    }

    override func tearDownWithError() throws {
        // Só apaga o diretório que este teste criou.
        if let dir, dir.lastPathComponent.hasPrefix("harbofly-clone-tests-") {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    private func write(_ name: String, _ content: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try Data(content.utf8).write(to: url)
        return url
    }

    private func leftovers() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix(".harbofly-clone-") }
    }

    func testClonePreservesContentAndCopyMetadata() throws {
        let content = String(repeating: "harbofly ", count: 10_000)
        let keeper = try write("keeper.txt", content)
        let copy = try write("copy.txt", content)
        chmod(copy.path, 0o640)
        let tag = Data("tag-value".utf8)
        _ = tag.withUnsafeBytes { setxattr(copy.path, "com.harbofly.test", $0.baseAddress, tag.count, 0, 0) }
        let oldDate = Date(timeIntervalSince1970: 1_600_000_000)
        try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: copy.path)
        let keeperBefore = try Data(contentsOf: keeper)

        let r = APFSClone.replaceWithClone(copy: copy, keeper: keeper, expectedSize: Int64(content.utf8.count))

        XCTAssertEqual(r, .cloned)
        XCTAssertEqual(try Data(contentsOf: copy), Data(content.utf8), "conteúdo da cópia igual")
        XCTAssertEqual(try Data(contentsOf: keeper), keeperBefore, "original intacto")
        var st = stat()
        XCTAssertEqual(lstat(copy.path, &st), 0)
        XCTAssertEqual(st.st_mode & 0o777, 0o640, "permissão da cópia preservada")
        var buf = [UInt8](repeating: 0, count: 64)
        let n = getxattr(copy.path, "com.harbofly.test", &buf, buf.count, 0, 0)
        XCTAssertEqual(n, tag.count, "xattr da cópia preservado")
        let mdate = try FileManager.default.attributesOfItem(atPath: copy.path)[.modificationDate] as? Date
        XCTAssertEqual(mdate?.timeIntervalSince1970 ?? 0, oldDate.timeIntervalSince1970, accuracy: 1)
        XCTAssertEqual(try leftovers(), [], "sem temporário largado")
    }

    func testDifferentContentIsSkippedAndUntouched() throws {
        let keeper = try write("a.txt", "aaaa")
        let copy = try write("b.txt", "bbbb")
        let r = APFSClone.replaceWithClone(copy: copy, keeper: keeper, expectedSize: 4)
        XCTAssertEqual(r, .skipped("changed"))
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "bbbb")
        XCTAssertEqual(try leftovers(), [])
    }

    func testHardLinkedCopyIsSkipped() throws {
        let keeper = try write("k.txt", "same")
        let copy = try write("c.txt", "same")
        XCTAssertEqual(link(copy.path, dir.appendingPathComponent("c-link.txt").path), 0)
        XCTAssertEqual(APFSClone.replaceWithClone(copy: copy, keeper: keeper, expectedSize: 4), .skipped("hardLink"))
    }

    func testLockedCopyIsSkipped() throws {
        let keeper = try write("k.txt", "same")
        let copy = try write("c.txt", "same")
        XCTAssertEqual(chflags(copy.path, UInt32(UF_IMMUTABLE)), 0)
        defer { chflags(copy.path, 0) }
        XCTAssertEqual(APFSClone.replaceWithClone(copy: copy, keeper: keeper, expectedSize: 4), .skipped("locked"))
    }

    func testSizeMismatchIsSkipped() throws {
        let keeper = try write("k.txt", "same")
        let copy = try write("c.txt", "same")
        XCTAssertEqual(APFSClone.replaceWithClone(copy: copy, keeper: keeper, expectedSize: 99), .skipped("changed"))
    }

    func testSameFileIsSkipped() throws {
        let f = try write("k.txt", "same")
        XCTAssertEqual(APFSClone.replaceWithClone(copy: f, keeper: f, expectedSize: 4), .skipped("sameFile"))
    }
}
