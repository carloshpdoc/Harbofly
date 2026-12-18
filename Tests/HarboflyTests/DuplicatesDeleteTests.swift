import XCTest
@testable import Harbofly

/// Remoção de duplicatas (2.1.1): cada cópia só sai depois de conferir de novo
/// que o original ainda existe e que o conteúdo ainda é igual. A busca pode ser
/// de dias atrás; antes, apagar o original no Finder e confirmar levava a última
/// cópia.
final class DuplicatesDeleteTests: XCTestCase {
    private var root: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("dupdel-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: root) }

    private func file(_ name: String, _ byte: UInt8, count: Int = 50_000) throws -> URL {
        let u = root.appendingPathComponent(name)
        try Data(repeating: byte, count: count).write(to: u)
        return u
    }

    func testCopyMayGoOnlyWhileTheOriginalIsStillTheSame() throws {
        let keeper = try file("orig.bin", 1)
        let copy = try file("copia.bin", 1)
        XCTAssertNil(DuplicateScanner.recheck(copy: copy, keeper: keeper, expectedSize: 50_000))

        // Cópia editada sem mudar o tamanho.
        try Data(repeating: 2, count: 50_000).write(to: copy)
        XCTAssertEqual(DuplicateScanner.recheck(copy: copy, keeper: keeper, expectedSize: 50_000), .changed)

        // Cópia que mudou de tamanho.
        try Data(repeating: 1, count: 10).write(to: copy)
        XCTAssertEqual(DuplicateScanner.recheck(copy: copy, keeper: keeper, expectedSize: 50_000), .changed)

        // Original apagado; original trocado por um link para a própria cópia.
        try Data(repeating: 1, count: 50_000).write(to: copy)
        try fm.removeItem(at: keeper)
        XCTAssertEqual(DuplicateScanner.recheck(copy: copy, keeper: keeper, expectedSize: 50_000), .originalMissing)
        try fm.createSymbolicLink(at: keeper, withDestinationURL: copy)
        XCTAssertEqual(DuplicateScanner.recheck(copy: copy, keeper: keeper, expectedSize: 50_000), .originalMissing)
    }

    /// De ponta a ponta: a busca achou o par, o original some antes da
    /// confirmação, e a cópia (agora a única) fica no lugar.
    func testDeleteKeepsTheLastCopyWhenTheOriginalIsGone() throws {
        let keeper = try file("orig.bin", 3)
        let copy = try file("copia.bin", 3)
        let k = DuplicateFile(url: keeper, size: 50_000, modified: Date(), isKeeper: true)
        let c = DuplicateFile(url: copy, size: 50_000, modified: Date())
        let scanner = DuplicateScanner()
        scanner.groups = [DuplicateGroup(size: 50_000, hash: "x", files: [k, c])]
        try fm.removeItem(at: keeper)

        scanner.delete([c], permanently: true)
        let deadline = Date().addingTimeInterval(10)
        while !scanner.justFinished && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertTrue(scanner.justFinished)
        XCTAssertTrue(fm.fileExists(atPath: copy.path), "a última cópia não pode sair")
        XCTAssertEqual(scanner.lastDeleteKept, 1)
        XCTAssertEqual(scanner.lastFreedBytes, 0)
    }
}
