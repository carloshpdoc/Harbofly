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
    /// A pasta de sessões do Claude Code do usuário que roda o teste.
    private let claude = "claude-\(getuid())"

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
        try file("\(claude)/proj/s1/x.bin"); try file("\(claude)/proj/s2/x.bin")
        try file("\(claude)/proj/live/x.bin")
        try touch("\(claude)/proj/live/x.bin", recent)
        XCTAssertEqual(names(TempFiles.select(node(claude, depth: 2), now: now, minBytes: 1)), ["s1", "s2"])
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
        try file("\(claude)/proj/old/x.bin"); try file("\(claude)/proj/live/x.bin")
        XCTAssertEqual(mkfifo(root.appendingPathComponent("\(claude)/proj/live/sock").path, 0o600), 0)
        XCTAssertEqual(names(TempFiles.select(node(claude, depth: 2), now: now, minBytes: 1)), ["old"])
    }

    /// Bug (1.18.3): qualquer `claude-<número>` contava como pasta de sessões, e a
    /// regra de sessões independentes oferecia a pasta ao lado de um socket. Só a
    /// do usuário atual conta; a de outro número fica protegida inteira pelo pipe.
    func testClaudeSessionsOnlyForOwnUID() throws {
        let other = "claude-\(getuid() + 1)"
        try file("\(other)/proj/old/x.bin"); try file("\(other)/proj/live/x.bin")
        XCTAssertEqual(mkfifo(root.appendingPathComponent("\(other)/proj/live/sock").path, 0o600), 0)
        XCTAssertTrue(TempFiles.select(node(other, depth: 2), now: now, minBytes: 1).isEmpty)
        XCTAssertEqual(TempFiles.kind(of: root.appendingPathComponent("\(other)/proj/old")), .other)
        XCTAssertEqual(TempFiles.kind(of: root.appendingPathComponent("\(claude)/proj/old")), .claudeSession)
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

    /// Bug (1.18.3): repo bare sem `.git` no nome (`git clone --bare x copia`) era
    /// oferecido em cuidado. Uma worktree em outro lugar quebraria, e commits só
    /// locais ficariam só na Lixeira. Reconhece como o git: HEAD + objects/ + refs/.
    func testBareRepoWithAnyNameBlocks() throws {
        try file("m/copia/HEAD", bytes: 23); try file("m/copia/objects/pack/p.pack")
        try file("m/copia/refs/heads/main", bytes: 41); try file("m/other/out.bin")
        XCTAssertEqual(node("m/copia").block, .git)
        XCTAssertEqual(node("m/copia", depth: 2).block, .git)
        XCTAssertEqual(node("m").block, .git)
        XCTAssertTrue(TempFiles.select(node("m/copia", depth: 2), now: now, minBytes: 1).isEmpty)
        XCTAssertEqual(names(TempFiles.select(node("m", depth: 2), now: now, minBytes: 1)), ["other"])
        // Um arquivo chamado HEAD sozinho não faz um repo.
        try file("n/HEAD"); try file("n/objects.txt"); try file("n/refs/x")
        XCTAssertNil(node("n").block)
    }

    /// O Cursor Agent sorteia uma pasta por sessão dentro do `cursor-sandbox-cache`
    /// e nunca volta a ela. A sessão em uso fica; as abandonadas saem inteiras e,
    /// paradas há `safeIdle`, como seguras.
    func testCursorSandboxCacheOffersIdleSessions() throws {
        let c = TempFiles.cursorSandboxName
        let live = "0123456789abcdef0123456789abcdef", old = "fedcba9876543210fedcba9876543210"
        try file("\(c)/\(old)/cargo-target/debug/x.rlib"); try file("\(c)/\(old)/npm/_cacache/x")
        try file("\(c)/\(live)/npm/x"); try touch("\(c)/\(live)/npm/x", recent)
        let n = TempFiles.measure(root.appendingPathComponent(c), depth: TempFiles.maxDepth, device: device,
                                  activeAfter: now.addingTimeInterval(-TempFiles.minIdle))
        XCTAssertEqual(n.block, .active)
        let offered = TempFiles.select(n, now: now, minBytes: 1)
        XCTAssertEqual(names(offered), [old])
        let u = try XCTUnwrap(offered.first).url
        XCTAssertEqual(TempFiles.kind(of: u), .cursorCache)
        XCTAssertEqual(TempFiles.label(for: u), "Cursor sandbox cache · fedcba98")
        let t0 = Date()
        XCTAssertEqual(TempFiles.tier(u, kind: .cursorCache, newest: t0.addingTimeInterval(-TempFiles.safeIdle), now: t0), .safe)
        XCTAssertEqual(TempFiles.tier(u, kind: .cursorCache, newest: t0.addingTimeInterval(-TempFiles.minIdle), now: t0), .caution)
    }

    /// Só o que o Cursor Agent cria vira seguro: pasta de nome desconhecido dentro
    /// da sessão, sessão sem nome hexadecimal ou arquivo solto ficam em cuidado.
    func testCursorSandboxUnknownContentIsCaution() throws {
        let c = TempFiles.cursorSandboxName
        try file("\(c)/aaaaaaaabbbbbbbb/npm/x"); try file("\(c)/aaaaaaaabbbbbbbb/notas.md")
        try file("\(c)/not-hex-name/npm/x")
        try file("\(c)/1111222233334444/cargo-target/x"); try file("\(c)/1111222233334444/pip/x")
        let t0 = Date(), yearAgo = t0.addingTimeInterval(-365 * 86_400)
        func tier(_ rel: String) -> Tier {
            let u = root.appendingPathComponent(rel)
            return TempFiles.tier(u, kind: TempFiles.kind(of: u), newest: yearAgo, now: t0)
        }
        XCTAssertEqual(tier("\(c)/aaaaaaaabbbbbbbb"), .caution)
        XCTAssertEqual(tier("\(c)/not-hex-name"), .caution)
        XCTAssertEqual(tier(c), .caution)   // tem sessão desconhecida dentro
        XCTAssertEqual(tier("\(c)/1111222233334444"), .safe)
        XCTAssertEqual(tier("\(c)/1111222233334444/cargo-target"), .safe)
        XCTAssertEqual(tier("\(c)/aaaaaaaabbbbbbbb/npm"), .safe)
        XCTAssertEqual(tier("\(c)/aaaaaaaabbbbbbbb/notas.md"), .caution)
    }

    /// O cache de módulos do Go guarda repos bare: a sessão não sai inteira, mas as
    /// outras ferramentas dela saem.
    func testCursorSessionWithRepoOffersOtherTools() throws {
        let c = TempFiles.cursorSandboxName, h = "abcdefabcdefabcd"
        try file("\(c)/\(h)/go-mod/cache/vcs/1f2e/HEAD", bytes: 23)
        try file("\(c)/\(h)/go-mod/cache/vcs/1f2e/objects/x"); try file("\(c)/\(h)/go-mod/cache/vcs/1f2e/refs/heads/m")
        try file("\(c)/\(h)/cargo-target/x")
        let n = TempFiles.measure(root.appendingPathComponent(c), depth: TempFiles.maxDepth, device: device,
                                  activeAfter: now.addingTimeInterval(-TempFiles.minIdle))
        let offered = TempFiles.select(n, now: now, minBytes: 1)
        XCTAssertEqual(names(offered), ["cargo-target"])
        XCTAssertEqual(TempFiles.label(for: try XCTUnwrap(offered.first).url), "Cursor sandbox cache · abcdefab/cargo-target")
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
        let sess = URL(fileURLWithPath: "/private/tmp/\(claude)/-Users-ana-Development-app/1f2e/scratchpad")
        XCTAssertEqual(TempFiles.kind(of: sess), .claudeSession)
        XCTAssertEqual(TempFiles.label(for: sess, home: "/Users/ana"), "Claude Code · Development-app")
        XCTAssertEqual(TempFiles.label(for: URL(fileURLWithPath: "/private/tmp/\(claude)"), home: "/Users/ana"),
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

    /// Bug (1.18.2): o `select` descia em qualquer nó bloqueado por git, inclusive
    /// no próprio repositório, e oferecia `Sources` ou `.git/objects` de dentro dele.
    /// Só pode descer em pasta que CONTÉM um repo mais abaixo.
    func testRepoContentsAreNeverOffered() throws {
        try file("R/.git/objects/pack/p.pack"); try file("R/.git/HEAD"); try file("R/Sources/a.swift")
        XCTAssertTrue(TempFiles.select(node("R", depth: TempFiles.maxDepth), now: now, minBytes: 1).isEmpty,
                      names(TempFiles.select(node("R", depth: TempFiles.maxDepth), now: now, minBytes: 1)).description)
        try file("W/.git"); try file("W/Sources/a.swift")   // worktree: .git é arquivo
        XCTAssertTrue(TempFiles.select(node("W", depth: TempFiles.maxDepth), now: now, minBytes: 1).isEmpty)
        try file("P/repo/.git/HEAD"); try file("P/repo/Sources/a.swift"); try file("P/other/a.bin")
        XCTAssertEqual(names(TempFiles.select(node("P", depth: TempFiles.maxDepth), now: now, minBytes: 1)), ["other"])
    }

    /// Só pasta de ferramenta conhecida vira segura, e só depois de `safeIdle`.
    func testTierSafeOnlyForKnownRegenerableFolders() throws {
        let t0 = Date()
        let idle = t0.addingTimeInterval(-TempFiles.safeIdle)
        let almost = t0.addingTimeInterval(-TempFiles.safeIdle + 60)
        try file("dd/info.plist"); try file("dd/Build/x")
        try file("dd/Logs/x"); try file("dd/SDKStatCaches.noindex/x"); try file("dd/.DS_Store")
        try file("maestro_xctestrunner_1/x"); try file("pytest-of-ana/x")
        try file("node-compile-cache/x"); try file("v8-compile-cache-501/x"); try file("TemporaryDirectory.ab12/x")
        for rel in ["dd", "maestro_xctestrunner_1", "pytest-of-ana", "node-compile-cache", "v8-compile-cache-501",
                    "TemporaryDirectory.ab12"] {
            let u = root.appendingPathComponent(rel)
            let k = TempFiles.kind(of: u)
            XCTAssertEqual(TempFiles.tier(u, kind: k, newest: idle, now: t0), .safe, rel)
            XCTAssertEqual(TempFiles.tier(u, kind: k, newest: almost, now: t0), .caution, rel)
            XCTAssertEqual(TempFiles.tier(u, kind: k, newest: nil, now: t0), .caution, rel)
        }
        // Registro de uma rodada de testes, prefixo genérico, arquivo solto: cuidado.
        try file("Checkout.xcresult/Info.plist"); try file("ResultBundle_1/x"); try file("XCTestRun/x")
        try file("uv-map-export/a.png"); try file("tsx-501/x"); try file("yarn--1794-0.3/x")
        try file("uv-unwrap.png"); try file("XCTest-crash.zip")
        try file("5F3A/driver.xctestrun")                              // UUID: não diz de quem é
        // `-derivedDataPath` dentro de uma pasta com código: a pasta inteira não é build.
        try file("mixed/info.plist"); try file("mixed/Build/x"); try file("mixed/Sources/main.swift")
        try file("mixed2/info.plist"); try file("mixed2/ModuleCache.noindex/x"); try file("mixed2/notas.md")
        let yearAgo = t0.addingTimeInterval(-365 * 86_400)
        for rel in ["Checkout.xcresult", "ResultBundle_1", "XCTestRun", "uv-map-export", "tsx-501",
                    "yarn--1794-0.3", "uv-unwrap.png", "XCTest-crash.zip", "5F3A", "mixed", "mixed2"] {
            let u = root.appendingPathComponent(rel)
            XCTAssertEqual(TempFiles.tier(u, kind: TempFiles.kind(of: u), newest: yearAgo, now: t0), .caution, rel)
        }
        let sess = URL(fileURLWithPath: "/private/tmp/\(claude)/p/s")
        XCTAssertEqual(TempFiles.tier(sess, kind: .claudeSession, newest: yearAgo, now: t0), .caution)
        XCTAssertGreaterThan(TempFiles.safeIdle, TempFiles.minIdle)
    }

    /// Projeto Xcode comum (`Info.plist` + `build/`) não é pasta de build: o APFS
    /// não diferencia maiúsculas e `fileExists` confundia os dois.
    func testXcodeProjectIsNotXcodeBuild() throws {
        try file("Foo/Info.plist"); try file("Foo/build/x"); try file("Foo/main.swift")
        XCTAssertEqual(TempFiles.kind(of: root.appendingPathComponent("Foo")), .other)
    }

    /// Rechecagem na hora de apagar, a mesma no app e no CLI.
    func testRefusalAtDeleteTime() throws {
        let f = try file("r/a.bin")
        let d = root.appendingPathComponent("r")
        XCTAssertNil(TempFiles.refusal(d, tier: .caution, now: now, open: []))
        XCTAssertEqual(TempFiles.refusal(d, tier: .caution, now: now, open: [f.path]), .busy)
        XCTAssertEqual(TempFiles.refusal(d, tier: .caution, now: now, open: nil), .busy)
        // Seguro exige `safeIdle`: criado há pouco menos de 3 dias (no relógio do teste), recusa.
        XCTAssertEqual(TempFiles.refusal(d, tier: .safe, now: now, open: []), .busy)
        XCTAssertNil(TempFiles.refusal(d, tier: .safe, now: now.addingTimeInterval(3_600), open: []))
        try touch("r/a.bin", recent)
        XCTAssertEqual(TempFiles.refusal(d, tier: .caution, now: now, open: []), .busy)
        XCTAssertEqual(TempFiles.refusal(root.appendingPathComponent("missing"), tier: .caution, now: now, open: []), .gone)
    }

    /// Bug (1.18.3): os arquivos abertos eram medidos uma vez, no começo do lote;
    /// um programa que abrisse a pasta depois não era visto. Agora a medida é por
    /// item e só depois do passeio (o mais perto possível da hora de apagar).
    func testRefusalMeasuresOpenFilesAfterTheWalk() throws {
        try file("r/a.bin")
        let d = root.appendingPathComponent("r")
        var calls = 0
        func openNow() -> [String]? { calls += 1; return [] }
        XCTAssertNil(TempFiles.refusal(d, tier: .caution, now: now, open: openNow()))
        XCTAssertEqual(calls, 1)
        try touch("r/a.bin", recent)   // voltou a ser usada: recusa sem precisar medir
        XCTAssertEqual(TempFiles.refusal(d, tier: .caution, now: now, open: openNow()), .busy)
        XCTAssertEqual(calls, 1)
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
