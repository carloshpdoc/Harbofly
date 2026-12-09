import XCTest
@testable import Harbofly

final class PriceFeedTests: XCTestCase {
    private func json(_ regions: String, schema: Int = 1) -> Data {
        Data(#"{"schema": \#(schema), "updated": "2026-12", "regions": {\#(regions)}}"#.utf8)
    }

    func testValidFeedParses() throws {
        let f = try XCTUnwrap(PriceFeed.parse(json(#""BR": {"price": 1800, "currency": "BRL"}, "US": {"price": 200, "currency": "USD"}"#)))
        XCTAssertEqual(f.updated, "2026-12")
        XCTAssertEqual(f.regions["BR"], .init(price: 1800, currency: "BRL"))
        XCTAssertEqual(f.regions.count, 2)
    }

    func testImplausibleValuesAreDroppedPerRegion() throws {
        // BR mil vezes maior, US zerado, GB com moeda trocada: todos fora; DE fica.
        let f = try XCTUnwrap(PriceFeed.parse(json(#"""
            "BR": {"price": 1500000, "currency": "BRL"}, "US": {"price": 0, "currency": "USD"},
            "GB": {"price": 200, "currency": "USD"}, "DE": {"price": 250, "currency": "EUR"}
            """#)))
        XCTAssertEqual(Array(f.regions.keys), ["DE"])
    }

    func testUnknownSchemaOrEmptyIsRejected() {
        XCTAssertNil(PriceFeed.parse(json(#""BR": {"price": 1500, "currency": "BRL"}"#, schema: 2)))
        XCTAssertNil(PriceFeed.parse(json("")))
        XCTAssertNil(PriceFeed.parse(Data("not json".utf8)))
    }

    func testNewRegionNeedsSaneValues() throws {
        let f = try XCTUnwrap(PriceFeed.parse(json(#""SE": {"price": 2500, "currency": "SEK"}, "XX": {"price": 5, "currency": "EURO"}"#)))
        XCTAssertEqual(Array(f.regions.keys), ["SE"], "moeda precisa de 3 letras")
    }

    func testCachedFallsBackWhenStoredDataIsInvalid() throws {
        let suite = "harbofly-price-tests-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        XCTAssertNil(PriceFeed.cached(defaults: d))
        d.set(Data("lixo".utf8), forKey: Prefs.ssdPriceFeed)
        XCTAssertNil(PriceFeed.cached(defaults: d))
    }
}
