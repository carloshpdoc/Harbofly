import XCTest
@testable import Harbofly

final class HealthTests: XCTestCase {
    private func stack(_ frames: [(String, Int)]) -> Data {
        // Aninha: o 1º é o topo da pilha, cada próximo é subFrame do anterior.
        var node: [String: Any]? = nil
        for (bin, off) in frames.reversed() {
            var f: [String: Any] = ["binaryName": bin, "offsetIntoBinaryTextSegment": off]
            if let node { f["subFrames"] = [node] }
            node = f
        }
        let root: [String: Any] = ["callStacks": [["threadAttributed": true, "callStackRootFrames": [node!]]]]
        return try! JSONSerialization.data(withJSONObject: root)
    }

    func testSignatureIsStableAndUsesOnlyOwnFrames() {
        let a = stack([("libsystem_kernel.dylib", 10), ("Harbofly", 100), ("Harbofly", 200), ("Harbofly", 300)])
        let b = stack([("libsystem_kernel.dylib", 99), ("Harbofly", 100), ("Harbofly", 200), ("Harbofly", 300)])
        let s1 = HealthMonitor.signature(a, binary: "Harbofly")
        XCTAssertEqual(s1.count, 8)
        XCTAssertEqual(s1, HealthMonitor.signature(a, binary: "Harbofly"), "estável")
        XCTAssertEqual(s1, HealthMonitor.signature(b, binary: "Harbofly"), "frames do sistema não mudam a assinatura")
        let c = stack([("Harbofly", 101), ("Harbofly", 200), ("Harbofly", 300)])
        XCTAssertNotEqual(s1, HealthMonitor.signature(c, binary: "Harbofly"))
    }

    func testSignatureFallbacks() {
        XCTAssertEqual(HealthMonitor.signature(stack([("AppKit", 1)]), binary: "Harbofly"), "system")
        XCTAssertEqual(HealthMonitor.signature(Data("x".utf8), binary: "Harbofly"), "none")
        XCTAssertEqual(HealthMonitor.hangBucket(3), "lt5s")
    }
}
