import XCTest
@testable import Harbofly

/// Painel de Apps (2.1.1): o tamanho do app dividido em app, dados e caches.
final class UninstallPanelTests: XCTestCase {
    /// Dados = Application Support, Containers, Group Containers e Application
    /// Scripts; o resto dos rastros é cache e preferência. O total não muda.
    func testLeftoversSplitIntoDataAndCaches() {
        let lib = "/Users/me/Library"
        let app = InstalledApp(
            name: "Steam", bundleID: "com.valvesoftware.steam",
            appURL: URL(fileURLWithPath: "/Applications/Steam.app"), appBytes: 1_700,
            leftovers: [
                URL(fileURLWithPath: "\(lib)/Application Support/Steam"),
                URL(fileURLWithPath: "\(lib)/Containers/com.valvesoftware.steam"),
                URL(fileURLWithPath: "\(lib)/Group Containers/group.valve"),
                URL(fileURLWithPath: "\(lib)/Caches/com.valvesoftware.steam"),
                URL(fileURLWithPath: "\(lib)/Preferences/com.valvesoftware.steam.plist"),
            ],
            leftoverSizes: [1_000, 300, 100, 15, 3],
            lastUsed: nil, vendor: "Valve", category: "Games")
        XCTAssertEqual(app.leftoverBytes, 1_418)
        XCTAssertEqual(app.leftoverDataBytes, 1_400)
        XCTAssertEqual(app.leftoverBytes - app.leftoverDataBytes, 18)
        XCTAssertEqual(app.totalBytes, 3_118)
    }
}
