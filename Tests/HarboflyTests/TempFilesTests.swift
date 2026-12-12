import XCTest
@testable import Harbofly

/// O ctime não dá pra forjar em teste (é a hora real da criação), então os
/// testes avaliam com o relógio 3 dias à frente: tudo criado agora está
/// "parado"; o que deve parecer recente recebe mtime perto desse futuro.
final class TempFilesTests: XCTestCase {
    private var root: URL!
    private var device: dev_t = 0
    private let fm = FileManager.default
    private let now = Date().addingTimeInterval(3 * 86_400)
    private var old: Date { Date().addingTimeInterval(-30 * 86_400) }
    private var recent: Date { now.addingTimeInterval(-600) }

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("tmpf-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var st = stat()
        XCTAssertEqual(lstat(root.path, &st), 0)
        device = st.st_dev
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: root) }

    @discardableResult
    private func file(_ rel: String, bytes: Int = 8192) throws -> URL {
        let u = root.appendingPathComponent(rel)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: bytes).write(to: u)
        return u
    }

    private func touch(_ rel: String, _ date: Date) throws {
        try fm.setAttributes([.modificationDate: date], ofItemAtPath: root.appendingPathComponent(rel).path)
    }

    private func node(_ rel: String, depth: Int = 0) -> TempFiles.Node {
        TempFiles.measure(root.appendingPathComponent(rel), depth: depth, device: device)
    }

    private func names(_ nodes: [TempFiles.Node]) -> [String] { nodes.map { $0.url.lastPathComponent }.sorted() }

    func testIdleFolderIsOfferedRecentIsNot() throws {
        try file("box/old/a.bin"); try file("box/new/a.bin")
        try touch("box/new/a.bin", recent)
        XCTAssertNil(node("box/old").block)
        XCTAssertEqual(TempFiles.select(node("box/old"), now: now, minBytes: 1).count, 1)
        XCTAssertTrue(TempFiles.select(node("box/new"), now: now, minBytes: 1).isEmpty)
    }

    /// Extraído agora com mtime antigo (tar/ditto/unzip): o ctime denuncia.
    func testRestoredOldMtimeIsNotIdle() throws {
        try file("x/a.bin")
        try touch("x/a.bin", old); try touch("x", old)
        let n = node("x")
        XCTAssertTrue(TempFiles.select(n, now: Date(), minBytes: 1).isEmpty)
    }

    /// Pasta-mãe ativa (sessão aberta) não sai, mas as irmãs paradas saem.
    func testActiveParentOffersOnlyIdleChildren() throws {
        try file("claude-501/proj/s1/x.bin"); try file("claude-501/proj/s2/x.bin")
        try file("claude-501/proj/live/x.bin")
        try touch("claude-501/proj/live/x.bin", recent)
        XCTAssertEqual(names(TempFiles.select(node("claude-501", depth: 2), now: now, minBytes: 1)), ["s1", "s2"])
    }

    /// Pipe dentro = um processo pode estar usando: o item não sai.
    func testNamedPipeBlocks() throws {
        try file("p/data.bin")
        XCTAssertEqual(mkfifo(root.appendingPathComponent("p/fifo").path, 0o600), 0)
        let n = node("p")
        XCTAssertEqual(n.block, .inUse)
        XCTAssertTrue(TempFiles.select(n, now: now, minBytes: 1).isEmpty)
    }

    /// Socket ao lado dos dados (Postgres de teste): a pasta de dados parada
    /// também não sai, porque o serviço dono está vivo.
    func testPipeProtectsSiblings() throws {
        try file("app/pgdata/base.bin")
        XCTAssertEqual(mkfifo(root.appendingPathComponent("app/.s.PGSQL.5432").path, 0o600), 0)
        XCTAssertTrue(TempFiles.select(node("app", depth: 2), now: now, minBytes: 1).isEmpty)
    }

    /// Pasta qualquer com algo ativo dentro: nada dela sai, nem a irmã parada
    /// (o mesmo serviço pode estar usando as duas).
    func testActiveGenericParentOffersNothing() throws {
        try file("builds/a/x.bin"); try file("builds/b/x.bin")
        try touch("builds/b/x.bin", recent)
        XCTAssertTrue(TempFiles.select(node("builds", depth: 2), now: now, minBytes: 1).isEmpty)
    }

    /// Repo + pipe na mesma mãe: o pipe prevalece, nada sai.
    func testPipeWinsOverGit() throws {
        try file("m/wt/.git", bytes: 40); try file("m/data/x.bin")
        XCTAssertEqual(mkfifo(root.appendingPathComponent("m/sock").path, 0o600), 0)
        let n = node("m", depth: 2)
        XCTAssertEqual(n.block, .inUse)
        XCTAssertTrue(TempFiles.select(n, now: now, minBytes: 1).isEmpty)
    }

    /// Passeio interrompido no 1º arquivo recente: o nó vira ativo e a mãe
    /// comum não desce (um socket depois dele não teria sido visto).
    func testEarlyStopMarksParentActive() throws {
        try file("q/live/x.bin"); try file("q/old/x.bin")
        try touch("q/live/x.bin", recent)
        let n = TempFiles.measure(root.appendingPathComponent("q"), depth: 1, device: device,
                                  activeAfter: now.addingTimeInterval(-TempFiles.minIdle))
        XCTAssertEqual(n.block, .active)
        XCTAssertTrue(TempFiles.select(n, now: now, minBytes: 1).isEmpty)
    }

    /// Exceção: na pasta de sessões do Claude Code cada sessão é independente.
    func testPipeInOneClaudeSessionKeepsOthers() throws {
        try file("claude-501/proj/old/x.bin"); try file("claude-501/proj/live/x.bin")
        XCTAssertEqual(mkfifo(root.appendingPathComponent("claude-501/proj/live/sock").path, 0o600), 0)
        XCTAssertEqual(names(TempFiles.select(node("claude-501", depth: 2), now: now, minBytes: 1)), ["old"])
    }

    /// Worktree dentro de pasta temporária: só o scanner de worktrees remove.
    /// A mãe parada não sai (levaria a worktree junto); a irmã sem git sai.
    func testGitInsideBlocksAncestorButNotSibling() throws {
        try file("s/scratch/wt/.git", bytes: 40)
        try file("s/scratch/wt/code.swift")
        try file("s/scratch/other/out.bin")
        let n = node("s", depth: 2)
        XCTAssertEqual(n.block, .git)
        XCTAssertEqual(names(TempFiles.select(n, now: now, minBytes: 1)), ["other"])
    }

    func testOtherVCSAndBareRepoBlock() throws {
        try file("h/.hg/store"); try file("b/proj.git/HEAD"); try file("j/.jj/repo")
        for rel in ["h", "b", "j"] { XCTAssertEqual(node(rel).block, .git, rel) }
    }

    /// Arquivo aberto por um processo (lsof) dentro do item: não sai.
    func testOpenFileBlocks() throws {
        let f = try file("o/a.bin")
        let n = node("o")
        XCTAssertEqual(TempFiles.select(n, now: now, minBytes: 1).count, 1)
        XCTAssertTrue(TempFiles.select(n, now: now, minBytes: 1, openPaths: [f.path]).isEmpty)
        XCTAssertTrue(TempFiles.isOpen(n.url.path, in: [n.url.path]))
        XCTAssertFalse(TempFiles.isOpen(n.url.path, in: [n.url.path + "-other/a"]))
    }

    func testSmallItemsAreNotOffered() throws {
        try file("tiny/a.bin", bytes: 10)
        XCTAssertTrue(TempFiles.select(node("tiny"), now: now, minBytes: 10_000_000).isEmpty)
    }

    func testStillIdle() throws {
        let f = try file("d/a.bin")
        let d = root.appendingPathComponent("d")
        XCTAssertTrue(TempFiles.stillIdle(d, now: now, open: []))
        // Sem medida de arquivos abertos: na dúvida, não apaga.
        XCTAssertFalse(TempFiles.stillIdle(d, now: now, open: nil))
        XCTAssertFalse(TempFiles.stillIdle(d, now: now, open: [f.path]))
        try touch("d/a.bin", recent)
        XCTAssertFalse(TempFiles.stillIdle(d, now: now, open: []))
        XCTAssertFalse(TempFiles.stillIdle(root.appendingPathComponent("missing"), now: now, open: []))
    }

    /// TMPDIR=/tmp não pode varrer /private/tmp duas vezes.
    func testRootsAreCanonicalAndDeduped() {
        XCTAssertEqual(TempFiles.roots(tmpdir: "/tmp").map(\.path), ["/private/tmp"])
        XCTAssertEqual(TempFiles.roots(tmpdir: "/private/tmp/").map(\.path), ["/private/tmp"])
        let r = TempFiles.roots().map(\.path)
        XCTAssertEqual(r.count, 2)
        XCTAssertTrue(r[1].hasPrefix("/private/var/folders/"), r[1])
    }

    /// O lsof devolve caminhos canônicos: a lista de abertos não pode vir vazia.
    func testOpenPathsMeasures() throws {
        let open = try XCTUnwrap(TempFiles.openPaths())
        XCTAssertGreaterThan(open.count, 0)
    }

    func testTopLevelSkips() throws {
        let sys = root.appendingPathComponent("com.apple.tccd")
        try fm.createDirectory(at: sys, withIntermediateDirectories: true)
        let link = root.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: sys)
        let mine = root.appendingPathComponent("mine")
        try fm.createDirectory(at: mine, withIntermediateDirectories: true)
        XCTAssertTrue(TempFiles.skipTopLevel(sys, uid: getuid()))
        XCTAssertTrue(TempFiles.skipTopLevel(link, uid: getuid()))
        XCTAssertFalse(TempFiles.skipTopLevel(mine, uid: getuid()))
        XCTAssertTrue(TempFiles.skipTopLevel(mine, uid: getuid() + 1))
    }

    func testKindAndLabel() throws {
        let sess = URL(fileURLWithPath: "/private/tmp/claude-501/-Users-ana-Development-app/1f2e/scratchpad")
        XCTAssertEqual(TempFiles.kind(of: sess), .claudeSession)
        XCTAssertEqual(TempFiles.label(for: sess, home: "/Users/ana"), "Claude Code · Development-app")
        XCTAssertEqual(TempFiles.label(for: URL(fileURLWithPath: "/private/tmp/claude-501"), home: "/Users/ana"),
                       "Claude Code")
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/private/tmp/claude-code-x")), .other)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/private/tmp/xcb.log")), .log)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/t/maestro_xctestrunner_1")), .testOutput)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/t/pytest-of-ana")), .testOutput)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/t/v8-compile-cache-501")), .runtimeCache)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/t/yarn--1794953613302-0.33")), .runtimeCache)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/t/ResultBundle_2026-12-09.xcresult")), .testOutput)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/t/App_2026.xcdistributionlogs")), .log)
        XCTAssertEqual(TempFiles.kind(of: URL(fileURLWithPath: "/t/TemporaryDirectory.00413v")), .xcodeBuild)
        try file("uuid/maestro-driver-ios-config.xctestrun")
        XCTAssertEqual(TempFiles.kind(of: root.appendingPathComponent("uuid")), .testOutput)
        try file("dd/info.plist"); try file("dd/Build/x")
        XCTAssertEqual(TempFiles.kind(of: root.appendingPathComponent("dd")), .xcodeBuild)
        XCTAssertEqual(TempFiles.label(for: root.appendingPathComponent("dd")), "dd")
    }

    /// Categoria vai pro analytics e pro histórico: nunca o nome da pasta.
    func testCategoriesAreKnownToAnalyticsAndVersioned() {
        for k in TempFiles.Kind.allCases {
            XCTAssertEqual(AnalyticsCategory.sanitize(k.category), k.category)
            XCTAssertNotNil(SizeLog.versionKey(k.category))
        }
    }
}

/// Opt-in (`HARBOFLY_TEMP_REAL=1`): imprime o que o scanner listaria nesta
/// máquina, com o tipo de cada item. Só leitura.
final class TempFilesRealTests: XCTestCase {
    func testPrintRealTempItems() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["HARBOFLY_TEMP_REAL"] == "1")
        for n in TempFiles.scan(minBytes: 10_000_000) {
            let k = TempFiles.kind(of: n.url)
            print("TEMPREAL \(k.category) \(n.bytes / 1_000_000) MB \(TempFiles.label(for: n.url)) | \(n.url.path)")
        }
    }
}
