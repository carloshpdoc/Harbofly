import XCTest
@testable import Harbofly

final class SeenItemsTests: XCTestCase {
    /// Sem referência (1ª execução) nada é novo; senão a lista inteira seria.
    func testNothingIsNewWithoutReference() {
        XCTAssertFalse(SeenItems.isNew("/a", seen: nil))
        XCTAssertTrue(SeenItems.isNew("/b", seen: ["/a"]))
        XCTAssertFalse(SeenItems.isNew("/a", seen: ["/a"]))
    }

    /// Lista completa vira a referência: o que saiu e voltou é novo de novo.
    func testCompleteListReplacesReference() {
        let s = SeenItems.afterViewing(seen: ["/a", "/gone"], shown: ["/a", "/b"], complete: true)
        XCTAssertEqual(s, ["/a", "/b"])
        XCTAssertTrue(SeenItems.isNew("/gone", seen: s))
    }

    /// Scan em andamento: só soma, para não marcar como novo o que não chegou.
    func testPartialListOnlyAdds() {
        let s = SeenItems.afterViewing(seen: ["/a", "/later"], shown: ["/b"], complete: false)
        XCTAssertEqual(s, ["/a", "/later", "/b"])
        XCTAssertEqual(SeenItems.afterViewing(seen: nil, shown: ["/b"], complete: false), ["/b"])
    }

    /// Bug: uma sessão de 1 s (abre e fecha pelo foco) dava a lista como vista e
    /// o selo sumia antes de o usuário abrir de verdade.
    func testBlipDoesNotCountAsViewed() {
        XCTAssertFalse(SeenItems.countsAsViewed(seconds: 1, cleanerVisible: true))
        XCTAssertFalse(SeenItems.countsAsViewed(seconds: 2, cleanerVisible: true))
        XCTAssertTrue(SeenItems.countsAsViewed(seconds: 3, cleanerVisible: true))
        XCTAssertFalse(SeenItems.countsAsViewed(seconds: 60, cleanerVisible: false))
    }

    func testRoundTrip() throws {
        let d = TestDefaults.make("seen")
        defer { TestDefaults.clear(d, "seen") }
        XCTAssertNil(SeenItems.load(d))
        SeenItems.save(["/b", "/a"], d)
        XCTAssertEqual(SeenItems.load(d), ["/a", "/b"])
    }
}
