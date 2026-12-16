import XCTest
@testable import Harbofly

final class DevProcessesTests: XCTestCase {
    private let uid: UInt32 = 501
    private let now = 1_000_000.0

    private func proc(_ pid: Int32, ppid: Int32 = 1, pgid: Int32? = nil, uid: UInt32 = 501,
                      tty: Bool = false, age: Double = 3_600, path: String = "/usr/local/bin/node",
                      args: [String] = ["node"], cwd: String? = nil, mem: Int64 = 100,
                      ports: [Int] = [], nohup: Bool = false) -> DevProcesses.Proc {
        DevProcesses.Proc(pid: pid, ppid: ppid, pgid: pgid ?? 9_999, uid: uid, hasTTY: tty,
                          startTs: now - age, path: path, args: args, cwd: cwd, hupIgnored: nohup,
                          footprint: mem, ports: ports)
    }

    private func classify(_ p: [DevProcesses.Proc], sims: [(udid: String, name: String)] = []) -> [DevProcesses.Item] {
        DevProcesses.classify(p, uid: uid, selfPID: 42, now: now, simulators: sims)
    }

    func testOrphanWatcherWithoutPortIsSafe() {
        let p = proc(100, args: ["node", "/x/yarn", "dev"])
        let r = classify([p])
        XCTAssertEqual(r.map(\.kind), [.orphanServer])
        XCTAssertEqual(r.first?.tier, .safe)
        XCTAssertEqual(r.first?.title, "yarn dev")
    }

    func testOrphanWithListeningPortNeedsConfirmation() {
        // rails -d / gunicorn -D / jupyter têm a mesma assinatura de órfão: com
        // porta aberta, alguém pode estar usando.
        let root = proc(100, args: ["node", "/x/yarn", "dev"])
        let child = proc(101, ppid: 100, args: ["node", "/x/vite"], ports: [5173])
        let r = classify([root, child])
        XCTAssertEqual(r.first?.tier, .caution)
        XCTAssertEqual(r.first?.ports, [5173], "porta de um filho conta")
        XCTAssertEqual(r.first?.children, ["vite"])
    }

    func testNohupOrphanNeedsConfirmation() {
        let p = proc(100, args: ["node", "/x/nodemon", "app.js"], nohup: true)
        XCTAssertEqual(classify([p]).first?.tier, .caution)
    }

    func testOrphanGradleDaemonIsBuildDaemonNotServer() {
        let args = ["java", "org.gradle.launcher.daemon.bootstrap.GradleDaemon", "8.10"]
        let p = proc(100, age: 7_200, path: "/usr/bin/java", args: args, ports: [52000])
        let r = classify([p])
        XCTAssertEqual(r.map(\.kind), [.buildDaemon])
        XCTAssertEqual(r.first?.tier, .caution)
    }

    func testMarkersMatchWholeWords() {
        XCTAssertTrue(classify([proc(100, args: ["python3", "observer.py", "--invite"])]).isEmpty,
                      "observer/invite não são dev server")
        XCTAssertTrue(classify([proc(101, path: "/x/node_exporter", args: ["node_exporter"])]).isEmpty,
                      "node_exporter não é node")
        XCTAssertEqual(classify([proc(102, args: ["python3", "-m", "http.server"], ports: [8000])]).count, 1,
                       "porta aberta basta")
    }

    func testShellWithTerminalIsNeverAnOrphan() {
        // 201 "-zsh" com pai = launchd num Mac real: abas abertas, não lixo.
        let shell = proc(200, tty: true, path: "/bin/zsh", args: ["-zsh"])
        XCTAssertTrue(classify([shell]).isEmpty)
    }

    func testIntentionalDaemonIsLeaderOfItsGroup() {
        // setsid → pgid == pid: quem virou daemon de propósito fica de fora.
        let daemon = proc(300, pgid: 300, args: ["node", "server.js", "--watch"], ports: [8080])
        XCTAssertTrue(classify([daemon]).isEmpty)
    }

    func testGroupLeaderStillAliveIsNotOrphan() {
        let leader = proc(400, ppid: 50, pgid: 400, tty: true, path: "/bin/zsh", args: ["-zsh"])
        let child = proc(401, pgid: 400, args: ["node", "vite"], ports: [5173])
        XCTAssertTrue(classify([leader, child]).isEmpty)
    }

    func testOrphanNonDevProcessIsIgnored() {
        let crashpad = proc(500, path: "/Applications/Chrome.app/x/chrome_crashpad_handler",
                            args: ["chrome_crashpad_handler", "--monitor-self"])
        XCTAssertTrue(classify([crashpad]).isEmpty)
    }

    func testOrphanMcpServerIsAgentHelper() {
        let mcp = proc(600, args: ["node", "/x/.bin/mcp-server-browsermcp"])
        XCTAssertEqual(classify([mcp]).map(\.kind), [.orphanAgentHelper])
    }

    func testOtherUsersAndSelfAreNeverListed() {
        let other = proc(700, uid: 0, args: ["node", "vite"], ports: [80])
        let me = proc(42, args: ["node", "vite"], ports: [81])
        XCTAssertTrue(classify([other, me]).isEmpty)
    }

    func testAgentSessionNeedsAgeAndCountsChildren() {
        let path = "/Users/u/.local/share/claude/versions/2.1.325"
        let old = proc(800, ppid: 70, pgid: 800, tty: true, age: 23 * 86_400, path: path,
                       args: ["claude"], mem: 300)
        let mcpChild = proc(801, ppid: 800, pgid: 800, args: ["node", "mcp-x"], mem: 50)
        let fresh = proc(810, ppid: 71, pgid: 810, tty: true, age: 3_600, path: path, args: ["claude"])
        let r = classify([old, mcpChild, fresh])
        XCTAssertEqual(r.count, 1)
        XCTAssertEqual(r.first?.kind, .agentSession)
        XCTAssertEqual(r.first?.tier, .caution)
        XCTAssertEqual(r.first?.title, "claude 2.1.325")
        XCTAssertEqual(r.first?.footprint, 350, "soma a árvore")
        XCTAssertEqual(r.first?.ownFootprint, 300, "a parte do próprio processo, pra linha dizer")
        XCTAssertEqual(r.first?.processCount, 2)
        XCTAssertEqual(r.first?.members, [DevProcesses.Member(title: "mcp-x", count: 1, footprint: 50)],
                       "a linha expande e diz o que são os filhos")
    }

    func testBuildDaemonNeedsMinimumAge() {
        let args = ["java", "-cp", "x", "org.gradle.launcher.daemon.bootstrap.GradleDaemon", "8.10"]
        let young = proc(900, pgid: 900, age: 60, path: "/usr/bin/java", args: args)
        let old = proc(901, pgid: 901, age: 7_200, path: "/usr/bin/java", args: args)
        let r = classify([young, old])
        XCTAssertEqual(r.map(\.pid), [901])
        XCTAssertEqual(r.first?.title, "GradleDaemon")
    }

    func testSimulatorsAreCautionAndSafeComesFirst() {
        let orphan = proc(100, args: ["uv", "run", "uvicorn", "app:app"], mem: 1)
        let r = classify([orphan], sims: [(udid: "ABC", name: "iPhone 17")])
        XCTAssertEqual(r.map(\.kind), [.orphanServer, .simulator])
        XCTAssertEqual(r.last?.id, "ABC")
    }

    func testTitlePrefersKnownTool() {
        let uv = proc(1, args: ["uv", "run", "--with-requirements", "dashboard/requirements.txt",
                                "uvicorn", "--app-dir", "dashboard", "app:app"])
        XCTAssertEqual(DevProcesses.shortTitle(uv), "uvicorn dashboard")
        let dj = proc(2, args: ["python3", "manage.py", "runserver"])
        XCTAssertEqual(DevProcesses.shortTitle(dj), "manage.py runserver")
    }

    func testProjectNameWalksUpToMarker() {
        let fs: Set<String> = ["/w/app/package.json"]
        XCTAssertEqual(DevProcesses.projectName("/w/app/src/server", exists: fs.contains), "app")
        XCTAssertEqual(DevProcesses.projectName("/w/loose", exists: { _ in false }), "loose")
        XCTAssertNil(DevProcesses.projectName(NSHomeDirectory(), exists: { _ in false }))
        XCTAssertNil(DevProcesses.projectName(nil))
    }
}
