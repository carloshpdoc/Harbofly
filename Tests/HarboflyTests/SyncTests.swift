import XCTest
@testable import Harbofly

final class SyncTests: XCTestCase {
    private func entry(id: String, src: CleanSource = .quick, cats: [String: Int64] = ["DerivedData": 5]) -> CleanLog.Entry {
        CleanLog.Entry(id: id, ts: 1_765_000_000, bytes: 5, count: 1, cats: cats, source: src)
    }

    func testRowCarriesOnlyGenericFields() {
        let r = SyncEngine.row(for: entry(id: "abc"), userID: "u1", deviceID: "d1")
        XCTAssertEqual(Set(r.keys), ["user_id", "id", "device_id", "ts", "bytes", "count", "src", "cats"])
        XCTAssertEqual(r["src"] as? String, "quick")
        XCTAssertEqual(r["cats"] as? [String: Int64], ["DerivedData": 5])
    }

    func testLegacyEntryUploadsWithoutCategories() {
        // Antes da 1.18 o CLI gravava o nome da pasta (no DerivedData, o do projeto).
        let legacy = entry(id: CleanLog.legacyID(ts: 1), src: .manual, cats: ["MeuProjeto-abc123": 5])
        let r = SyncEngine.row(for: legacy, userID: "u1", deviceID: "d1")
        XCTAssertEqual(r["src"] as? String, "legacy")
        XCTAssertEqual((r["cats"] as? [String: Int64])?.isEmpty, true)
    }

    func testDownloadedRowParsesBackIntoEntry() throws {
        let row: [String: Any] = ["id": "x1", "ts": "2026-12-01T10:00:00.123+00:00", "bytes": 1024,
                                  "count": 3, "src": "auto", "cats": ["node_modules": 1024]]
        let raw = try XCTUnwrap(SyncEngine.localRaw(fromRow: row))
        let e = try XCTUnwrap(CleanLog.parse([raw]).first)
        XCTAssertEqual(e.id, "x1")
        XCTAssertEqual(e.source, .auto)
        XCTAssertEqual(e.bytes, 1024)
        XCTAssertEqual(e.cats, ["node_modules": 1024])
        XCTAssertEqual(e.ts, 1_796_119_200.123, accuracy: 0.01)
    }

    func testMalformedRowIsDropped() {
        XCTAssertNil(SyncEngine.localRaw(fromRow: ["id": "x", "ts": "ontem", "bytes": 1]))
        XCTAssertNil(SyncEngine.localRaw(fromRow: ["ts": "2026-12-01T10:00:00Z", "bytes": 1]))
    }

    func testSessionParsing() throws {
        let json: [String: Any] = ["access_token": "a", "refresh_token": "r", "expires_in": 3600,
                                   "user": ["id": "u1", "email": "x@y.com"]]
        let s = try XCTUnwrap(AuthAPI.session(from: json, fallbackEmail: "z@z.com", now: 100))
        XCTAssertEqual(s.expiresAt, 3700)
        XCTAssertEqual(s.userID, "u1")
        XCTAssertEqual(s.email, "x@y.com")
        XCTAssertNil(AuthAPI.session(from: ["access_token": "a"], fallbackEmail: ""))
    }

    func testEmailCheck() async {
        await MainActor.run {
            XCTAssertTrue(AccountManager.looksLikeEmail("a@b.co"))
            XCTAssertFalse(AccountManager.looksLikeEmail("a@b"))
            XCTAssertFalse(AccountManager.looksLikeEmail("a b@c.com"))
        }
    }
}
