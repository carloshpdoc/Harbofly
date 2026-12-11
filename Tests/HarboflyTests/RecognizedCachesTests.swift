import XCTest
@testable import Harbofly

final class RecognizedCachesTests: XCTestCase {
    /// A lista fixa que existia antes de virar derivada da tabela: nenhum pode sumir.
    func testKeepsEveryPreviouslyRecognizedCache() {
        let before: Set<String> = ["org.swift.swiftpm", "CocoaPods", "Homebrew", "Yarn", "pnpm",
                                   "pip", "uv", "go-build", "JetBrains", "ms-playwright", "Google"]
        XCTAssertTrue(before.isSubset(of: DiskScanner.recognizedCacheNames),
                      "faltando: \(before.subtracting(DiskScanner.recognizedCacheNames))")
    }

    func testOnlyTopLevelCacheFoldersAreRecognized() {
        // Caminho aninhado (Containers/.../Caches/...) não é pasta de ~/Library/Caches.
        XCTAssertFalse(DiskScanner.recognizedCacheNames.contains { $0.contains("/") })
        XCTAssertFalse(DiskScanner.recognizedCacheNames.contains("AppInstallationBinaryDeltas"))
    }

    /// Categoria nova sem marca de versão dispara alerta de crescimento falso
    /// na 1ª medição depois de atualizar (ver SizeLog.versionedCategories).
    func testNewCachesAreVersionedAndReportedByName() {
        let added = ["Mozilla.sccache", "ccache", "vscode-cpptools", "dotslash", "puccinialin",
                     "copilot", "claude-cli-nodejs", "pypoetry", "Firefox", "BraveSoftware",
                     "com.brave.Browser", "Arc", "company.thebrowser.Browser", "net.imput.helium",
                     "com.spotify.client"]
        for name in added {
            XCTAssertTrue(DiskScanner.recognizedCacheNames.contains(name), name)
            XCTAssertNotNil(SizeLog.versionKey(name), name)
            XCTAssertEqual(AnalyticsCategory.sanitize(name), name, name)
        }
    }

    func testBrowsersAreNeverSafe() {
        let browsers = ["Firefox", "BraveSoftware", "com.brave.Browser", "Arc", "copilot", "pypoetry",
                        "company.thebrowser.Browser", "net.imput.helium", "com.spotify.client"]
        for spec in DiskScanner.librarySpecs where browsers.contains((spec.0 as NSString).lastPathComponent) {
            XCTAssertEqual(spec.2, .caution, spec.0)
        }
    }
}
