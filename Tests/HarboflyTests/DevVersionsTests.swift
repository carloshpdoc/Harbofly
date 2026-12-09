import XCTest
@testable import Harbofly

final class DevVersionsTests: XCTestCase {

    // MARK: numeric / isNewer

    func testNumericParsesCommonVersionNames() {
        XCTAssertEqual(DevVersions.numeric("v24.12.0"), [24, 12, 0])
        XCTAssertEqual(DevVersions.numeric("cpython-3.10.19-macos-aarch64-none"), [3, 10, 19])
        XCTAssertEqual(DevVersions.numeric("2026.11.13-eacade1"), [2026, 11, 13])
        XCTAssertEqual(DevVersions.numeric("0.175.0-aarch64-apple-darwin"), [0, 175, 0])
        XCTAssertEqual(DevVersions.numeric("latest"), [])
    }

    func testIsNewerComparesNumericallyNotLexically() {
        XCTAssertTrue(DevVersions.isNewer("2.1.340", than: "2.1.99"))
        XCTAssertTrue(DevVersions.isNewer("4.200.5", than: "4.40.0"))
        XCTAssertFalse(DevVersions.isNewer("3.42.0", than: "3.42.2"))
        XCTAssertTrue(DevVersions.isNewer("24.1.1", than: "24.1"))
    }

    // MARK: agentes (Claude Code, Cursor agent, Codex)

    func testAgentKeepsInUseAndNewest() {
        let installed = ["2.1.325", "2.1.337", "2.1.339", "2.1.340"]
        let offered = DevVersions.agentVersionsToOffer(installed: installed, inUse: ["2.1.339"])
        XCTAssertEqual(Set(offered), ["2.1.325", "2.1.337"])
        XCTAssertFalse(offered.contains("2.1.339"), "versão em uso nunca é oferecida")
        XCTAssertFalse(offered.contains("2.1.340"), "a mais nova fica")
    }

    func testAgentOffersNothingWhenInUseIsUnknown() {
        let installed = ["2.1.325", "2.1.340"]
        XCTAssertEqual(DevVersions.agentVersionsToOffer(installed: installed, inUse: []), [])
        XCTAssertEqual(DevVersions.agentVersionsToOffer(installed: installed, inUse: ["9.9.9"]), [])
    }

    func testAgentWithSingleVersionOffersNothing() {
        XCTAssertEqual(DevVersions.agentVersionsToOffer(installed: ["1.0.0"], inUse: ["1.0.0"]), [])
    }

    // MARK: runtimes

    func testRuntimeOffersSupersededWithinMajor() {
        let r = DevVersions.runtimeVersionsToOffer(installed: ["v24.12.0", "v24.13.0", "v22.1.0"],
                                                   inUse: [], seriesDepth: 1)
        XCTAssertEqual(r.map(\.version), ["v24.12.0"])
        XCTAssertEqual(r.first?.newer, "v24.13.0")
    }

    func testRuntimeNeverOffersVersionInUse() {
        let r = DevVersions.runtimeVersionsToOffer(installed: ["3.42.0", "3.42.2", "4.40.0", "4.200.5"],
                                                   inUse: ["3.42.0"], seriesDepth: 1)
        XCTAssertEqual(Set(r.map(\.version)), ["4.40.0"])
    }

    func testPythonSeriesIsMajorMinor() {
        let installed = ["cpython-3.10.19-macos", "cpython-3.11.14-macos", "cpython-3.11.9-macos"]
        let r = DevVersions.runtimeVersionsToOffer(installed: installed, inUse: [], seriesDepth: 2)
        XCTAssertEqual(r.map(\.version), ["cpython-3.11.9-macos"], "3.10 e 3.11 são séries diferentes")
    }

    func testRuntimeIgnoresNamesWithoutNumbers() {
        let r = DevVersions.runtimeVersionsToOffer(installed: ["latest", "lts", "24.18.0"],
                                                   inUse: [], seriesDepth: 1)
        XCTAssertTrue(r.isEmpty)
    }

    func testSeriesSeparatesInterpretersArchesAndDistributions() {
        func offered(_ v: [String], depth: Int = 2) -> Set<String> {
            Set(DevVersions.runtimeVersionsToOffer(installed: v, inUse: [], seriesDepth: depth).map(\.version))
        }
        XCTAssertEqual(offered(["pypy3.10-7.3.12", "3.10.13"]), [], "pypy não é superado por CPython")
        XCTAssertEqual(offered(["cpython-3.12.4-macos-aarch64-none", "cpython-3.12.4-macos-x86_64-none"]), [],
                       "arquiteturas diferentes não competem")
        XCTAssertEqual(offered(["temurin-17.0.2", "zulu-17.0.9"]), [], "distribuições de Java diferentes")
        XCTAssertEqual(offered(["3.13.0t", "3.13.1"]), [], "free-threaded é outra variante")
        XCTAssertEqual(offered(["cpython-3.12.3-macos-aarch64-none", "cpython-3.12.4-macos-aarch64-none"]),
                       ["cpython-3.12.3-macos-aarch64-none"], "mesma série e arquitetura: a antiga sai")
        XCTAssertEqual(offered(["1.21.5", "1.22.0"]), [], "Go 1.21 e 1.22 são séries diferentes")
    }

    // MARK: Application Support

    func testAppSupportFolderMatching() {
        let ids: Set<String> = ["com.google.Chrome", "com.hnc.Discord", "com.anthropic.claudefordesktop"]
        let names: Set<String> = ["Google Chrome", "Discord", "Claude", "BambuStudio"]
        func belongs(_ f: String) -> Bool {
            DevVersions.belongsToInstalledApp(folder: f, bundleIDs: ids, appNames: names)
        }
        XCTAssertTrue(belongs("Google"), "pedaço do bundle-id")
        XCTAssertTrue(belongs("discord"), "nome sem diferenciar maiúsculas")
        XCTAssertTrue(belongs("Claude"))
        XCTAssertTrue(belongs("BambuStudioBeta"), "prefixo do nome do app")
        XCTAssertTrue(belongs("com.apple.sharedfilelist"), "pasta da Apple é do sistema")
        XCTAssertTrue(belongs("AB"), "nome curto demais não é julgado")
        XCTAssertFalse(belongs("Samsung"), "sem app instalado correspondente")
    }
}
