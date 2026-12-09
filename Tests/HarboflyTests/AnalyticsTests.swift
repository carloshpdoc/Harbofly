import XCTest
@testable import Harbofly

final class AnalyticsTests: XCTestCase {

    /// Valores que de fato chegaram ao GA4 antes do filtro (2026-12-09).
    func testLeakedValuesBecomeGeneric() {
        let personal = ["agente-sdr-imobiliario", "api-kotta", "amigo-local-backend", "pr-tribunal",
                        "claude-brain", "agentic-tasks", "hw6venv", "game-agent", "huashu-motion"]
        for v in personal {
            XCTAssertEqual(AnalyticsCategory.sanitize(v), "other", v)
        }
        XCTAssertEqual(AnalyticsCategory.sanitize("com.imobie.AnyUnlock"), "app_data")
        XCTAssertEqual(AnalyticsCategory.sanitize("com.follow.clash"), "app_data")
        XCTAssertEqual(AnalyticsCategory.sanitize("iPhone16,1 27.0 (24A5390f)"), "DeviceSupport")
        XCTAssertEqual(AnalyticsCategory.sanitize("16.6 (20G75) arm64e"), "DeviceSupport")
        XCTAssertEqual(AnalyticsCategory.sanitize("appsupport:Discord"), "appsupport")
    }

    func testGenericCategoriesPassThrough() {
        for v in ["DerivedData", "node_modules", "Homebrew", ".npm", "org.swift.swiftpm", "huggingface",
                  "ms-playwright", "Docker", "worktree", "ClaudeCode", ".gradle", "Pods", "pip"] {
            XCTAssertEqual(AnalyticsCategory.sanitize(v), v, v)
        }
        XCTAssertEqual(AnalyticsCategory.sanitize("runtime:nvm:node"), "runtime:nvm:node")
        XCTAssertEqual(AnalyticsCategory.sanitize("runtime:mise:meu projeto/x"), "runtime:other")
    }

    func testNothingSanitizedLooksLikeAPathOrPersonalData() {
        let samples = ["/Users/x/proj", "~/Library/x", "a@b.com", String(repeating: "x", count: 300)]
        for v in samples {
            let out = AnalyticsCategory.sanitize(v)
            XCTAssertFalse(out.contains("/") || out.contains("~") || out.contains("@"), out)
            XCTAssertLessThanOrEqual(out.count, 100)
        }
    }

    func testDailyOnce() throws {
        let suite = "harbofly-analytics-tests-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        let t0 = Date(timeIntervalSince1970: 1_796_119_200)
        XCTAssertTrue(Analytics.dailyOnce("k", defaults: d, now: t0))
        XCTAssertFalse(Analytics.dailyOnce("k", defaults: d, now: t0.addingTimeInterval(3600)))
        XCTAssertTrue(Analytics.dailyOnce("other", defaults: d, now: t0))
        XCTAssertTrue(Analytics.dailyOnce("k", defaults: d, now: t0.addingTimeInterval(86_400)))
    }
}

final class AnalyticsProductTests: XCTestCase {
    private var suite: String!
    private var d: UserDefaults!

    override func setUpWithError() throws {
        suite = "harbofly-hb-tests-\(UUID().uuidString)"
        d = try XCTUnwrap(UserDefaults(suiteName: suite))
    }
    override func tearDownWithError() throws { d.removePersistentDomain(forName: suite) }

    func testHeartbeatAtMostOnceBackgroundThenOnceHuman() {
        let t = Date(timeIntervalSince1970: 1_796_119_200)
        XCTAssertNotNil(Analytics.heartbeatState(human: false, defaults: d, now: t))
        XCTAssertNil(Analytics.heartbeatState(human: false, defaults: d, now: t.addingTimeInterval(60)))
        let human = Analytics.heartbeatState(human: true, defaults: d, now: t.addingTimeInterval(120))
        XCTAssertEqual(human?.human, true, "abrir o app depois do sinal de fundo manda de novo")
        XCTAssertNil(Analytics.heartbeatState(human: true, defaults: d, now: t.addingTimeInterval(180)))
        XCTAssertNil(Analytics.heartbeatState(human: false, defaults: d, now: t.addingTimeInterval(240)))
        XCTAssertNotNil(Analytics.heartbeatState(human: false, defaults: d, now: t.addingTimeInterval(86_400)),
                        "dia seguinte")
    }

    func testHeartbeatPassiveFlagComesFromAutoCleanToday() {
        let t = Date(timeIntervalSince1970: 1_796_119_200)
        CleanLog.record(bytes: 10, count: 1, byCategory: [:], source: .auto,
                        now: t.timeIntervalSince1970 - 60, defaults: d)
        XCTAssertEqual(Analytics.heartbeatState(human: false, defaults: d, now: t)?.passive, true)
    }

    func testTimeBuckets() {
        XCTAssertEqual(Analytics.timeBucket(60), "lt5m")
        XCTAssertEqual(Analytics.timeBucket(1_800), "lt1h")
        XCTAssertEqual(Analytics.timeBucket(7_200), "lt1d")
        XCTAssertEqual(Analytics.timeBucket(3 * 86_400), "lt7d")
        XCTAssertEqual(Analytics.timeBucket(30 * 86_400), "gte7d")
        XCTAssertEqual(Analytics.percentBucket(0.1), "10pct")
    }
}

final class CLIAnalyticsTests: XCTestCase {
    func testCLIOptOutConvention() {
        XCTAssertTrue(Analytics.cliOptedOut(["DO_NOT_TRACK": "1"]))
        XCTAssertTrue(Analytics.cliOptedOut(["HARBOFLY_NO_ANALYTICS": "true"]))
        XCTAssertFalse(Analytics.cliOptedOut(["DO_NOT_TRACK": "0"]))
        XCTAssertFalse(Analytics.cliOptedOut([:]))
    }
    func testCanonicalNamesHaveNoArguments() {
        XCTAssertEqual(CLI.canonicalName("duplicates"), "dups")
        XCTAssertEqual(CLI.canonicalName("disks"), "volumes")
        XCTAssertEqual(CLI.canonicalName("-h"), "help")
    }
}
