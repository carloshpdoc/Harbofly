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
