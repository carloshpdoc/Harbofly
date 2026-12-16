import XCTest
@testable import Harbofly

/// Pastas de projeto e a busca de build artifacts nelas (1.19.0): um projeto Rust
/// com 44 GB de `target` fora de `~/Development` não aparecia no app.
final class DevRootsTests: XCTestCase {
    private var home: URL!
    private let fm = FileManager.default
    private let cargoTag = """
        Signature: 8a477f597d28d172789f06886806bc55
        # This file is a cache directory tag created by cargo.
        # For information about cache directory tags see https://bford.info/cachedir/

        """

    override func setUpWithError() throws {
        let raw = fm.temporaryDirectory.appendingPathComponent("devroots-\(UUID().uuidString)")
        try fm.createDirectory(at: raw, withIntermediateDirectories: true)
        // Forma canônica (/var → /private/var), a mesma que a listagem devolve.
        home = URL(fileURLWithPath: try XCTUnwrap(TempFiles.canonical(raw.path)), isDirectory: true)
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: home) }

    @discardableResult
    private func file(_ rel: String, _ text: String = "x") throws -> URL {
        let u = home.appendingPathComponent(rel)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: u)
        return u
    }

    private func dir(_ rel: String) -> URL { home.appendingPathComponent(rel) }

    private var defaults: UserDefaults!

    /// Pasta de projetos achada sozinha, com qualquer nome: direto na home com 1
    /// projeto, um nível abaixo com 2, ou um projeto solto na home. Pasta sem
    /// projeto, pasta protegida pelo macOS e pasta escondida não entram.
    func testDetectsProjectFoldersByWhatIsInside() throws {
        defaults = TestDefaults.make("devroots")
        defer { TestDefaults.clear(defaults, "devroots") }
        try file("Development/x")                                   // sempre conta, mesmo vazia
        try file("Projetos-Pedro/experience-bffs/Cargo.toml")      // 1 projeto direto na home
        try file("work/acme/api/.git/HEAD"); try file("work/acme/web/package.json")   // 2, um nível abaixo
        try file("work/solo/one/go.mod")                            // 1 só, um nível abaixo: não
        try file("loose-app/Package.swift")                         // projeto solto na home
        try file("Documents/proj/package.json")                     // protegida
        try file("Dropbox/proj/package.json")                       // nuvem
        try file(".hidden/proj/package.json")
        try file("notes/plain/readme.txt")                          // nenhum projeto
        try fm.createSymbolicLink(at: dir("code"), withDestinationURL: dir("Projetos-Pedro"))
        let found = DevRoots.existing(home: home, defaults: defaults).map {
            $0.path.replacingOccurrences(of: home.path + "/", with: "")
        }
        XCTAssertEqual(found.first, "Development")
        XCTAssertEqual(Set(found), ["Development", "Projetos-Pedro", "work/acme", "loose-app"])
    }

    /// O que o usuário acrescenta entra, o que ele tira sai, e a lista não repete
    /// a mesma pasta (maiúsculas no APFS, link).
    func testUserAddsAndRemovesFolders() throws {
        defaults = TestDefaults.make("devroots")
        defer { TestDefaults.clear(defaults, "devroots") }
        try file("Development/app/package.json")
        try file("Documents/Clientes/site/package.json")
        let clientes = dir("Documents/Clientes")
        func searched() -> [String] {
            DevRoots.existing(home: home, defaults: defaults).map(\.lastPathComponent)
        }
        XCTAssertEqual(searched(), ["Development"])
        DevRoots.add(clientes, home: home, defaults: defaults)
        DevRoots.add(clientes, home: home, defaults: defaults)               // de novo: não repete
        DevRoots.add(dir("development"), home: home, defaults: defaults)     // mesma pasta no APFS
        XCTAssertEqual(searched(), ["Development", "Clientes"])
        let folders = DevRoots.folders(home: home, defaults: defaults)
        XCTAssertEqual(folders.map(\.origin), [.detected, .added])
        // Tirar a detectada da busca: continua na lista, marcada.
        DevRoots.setExcluded(folders[0], true, defaults: defaults)
        XCTAssertEqual(searched(), ["Clientes"])
        XCTAssertEqual(DevRoots.folders(home: home, defaults: defaults).map(\.excluded), [true, false])
        // Acrescentar a que estava tirada só a devolve.
        DevRoots.add(dir("Development"), home: home, defaults: defaults)
        XCTAssertEqual(searched(), ["Development", "Clientes"])
        // Esquecer a acrescentada.
        DevRoots.forget(folders[1], defaults: defaults)
        XCTAssertEqual(searched(), ["Development"])
        XCTAssertTrue(DevRoots.contains(dir("Development/app/node_modules").path,
                                        roots: DevRoots.existing(home: home, defaults: defaults)))
        XCTAssertFalse(DevRoots.contains(dir("Development2/app").path,
                                         roots: DevRoots.existing(home: home, defaults: defaults)))
    }

    /// O `target` do cargo se reconhece pelo que o próprio cargo grava nele.
    func testCargoTargetIsRecognizedByItsOwnTag() throws {
        try file("a/target/CACHEDIR.TAG", cargoTag)
        try file("b/target/.rustc_info.json", "{}")
        // Mesma assinatura do padrão, mas de outra ferramenta.
        try file("c/target/CACHEDIR.TAG", "Signature: 8a477f597d28d172789f06886806bc55\n# created by ccache\n")
        try file("d/target/notes.txt")
        try file("e/build/CACHEDIR.TAG", cargoTag)
        try fm.createDirectory(at: dir("f/target"), withIntermediateDirectories: true)
        XCTAssertEqual(mkfifo(dir("f/target/CACHEDIR.TAG").path, 0o600), 0)   // não pode travar lendo
        XCTAssertTrue(DiskScanner.isCargoTarget(dir("a/target")))
        XCTAssertTrue(DiskScanner.isCargoTarget(dir("b/target")))
        for rel in ["c/target", "d/target", "e/build", "f/target"] {
            XCTAssertFalse(DiskScanner.isCargoTarget(dir(rel)), rel)
        }
        // Sem Cargo.toml ao lado (CARGO_TARGET_DIR) também conta.
        XCTAssertTrue(DiskScanner.isBuildArtifact(dir("a/target")))
        XCTAssertFalse(DiskScanner.isBuildArtifact(dir("d/target")))
    }

    /// Qualquer artifact até 3 níveis em cada raiz; mais fundo só o `target` do
    /// cargo. Nada dentro de `.git`, e a mesma pasta não entra duas vezes.
    func testCandidatesAcrossRootsAndDepth() throws {
        try file("Development/app/package.json"); try file("Development/app/node_modules/x/index.js")
        try file("Projects/a/b/c/package.json")
        try file("Projects/org/team/experience-bffs/Cargo.toml")
        try file("Projects/org/team/experience-bffs/target/CACHEDIR.TAG", cargoTag)
        try file("Projects/a/b/c/d/svc/target/CACHEDIR.TAG", cargoTag)        // fundo, cargo: entra
        try file("Projects/a/b/c/d/web/node_modules/x/index.js")              // fundo, não é cargo
        try file("Projects/a/b/c/d/web/package.json")
        try file("Projects/a/b/c/d/old/target/notes.txt")                      // fundo, sem etiqueta
        try file("Projects/a/b/c/d/e/f/g/target/CACHEDIR.TAG", cargoTag)      // além do limite
        try file("Projects/repo/.git/x/y/target/CACHEDIR.TAG", cargoTag)       // dentro do .git
        try file("Projects/a/b/c/node_modules/deep/target/CACHEDIR.TAG", cargoTag)  // dentro de um artifact
        let roots = [dir("Development"), dir("Projects")]
        let found = DiskScanner.artifactCandidates(in: roots + roots).map {
            $0.path.replacingOccurrences(of: home.path + "/", with: "")
        }.sorted()
        XCTAssertEqual(found, [
            "Development/app/node_modules",
            "Projects/a/b/c/d/svc/target",
            "Projects/a/b/c/node_modules",
            "Projects/org/team/experience-bffs/target",
        ])
    }

    /// Revisão 1.19.0 (F1): `build` não exige marcador, então numa pasta de trabalho
    /// com um projeto qualquer, `obra-casa/build/` (fotos) virava seguro. Agora o
    /// artifact tem de estar dentro de um projeto.
    func testArtifactMustBeInsideAProject() throws {
        try file("Trabalho/site/package.json")
        try file("Trabalho/site/build/index.html")
        try file("Trabalho/obra-casa/build/foto.jpg")
        try file("Trabalho/mono/.git/HEAD"); try file("Trabalho/mono/pkg/lib/__pycache__/x.pyc")
        let found = DiskScanner.artifactCandidates(in: [dir("Trabalho")]).map {
            $0.path.replacingOccurrences(of: home.path + "/", with: "")
        }.sorted()
        XCTAssertEqual(found, ["Trabalho/mono/pkg/lib/__pycache__", "Trabalho/site/build"])
    }

    /// Revisão 1.19.0: `build/` com arquivo versionado é código do projeto (recursos
    /// do electron-builder, `vendor/` do Go commitado), não build.
    func testTrackedFolderIsNotAnArtifact() throws {
        let repo = dir("app")
        try file("app/package.json"); try file("app/build/icon.icns"); try file("app/dist/out.js")
        func git(_ args: String...) throws {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            p.arguments = ["-C", repo.path] + args
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            try p.run(); p.waitUntilExit()
            XCTAssertEqual(p.terminationStatus, 0, args.joined(separator: " "))
        }
        try git("init", "-q"); try git("add", "build/icon.icns")
        XCTAssertTrue(DiskScanner.hasTrackedFiles(dir("app/build")))
        XCTAssertFalse(DiskScanner.hasTrackedFiles(dir("app/dist")))
        XCTAssertFalse(DiskScanner.hasTrackedFiles(dir("Projects/fora-de-repo")))
    }

    /// Revisão 1.19.0 (F2): tirar uma pasta da busca tira tudo dentro dela, mesmo
    /// quando a pasta-mãe vira pasta de projetos; e ela continua na lista.
    func testExcludedFolderStaysOutWithItsSubtree() throws {
        defaults = TestDefaults.make("devroots")
        defer { TestDefaults.clear(defaults, "devroots") }
        try file("Trabalho/Clientes/a/.git/HEAD"); try file("Trabalho/Clientes/b/package.json")
        try file("Trabalho/Clientes/b/node_modules/x/index.js")
        let clientes = try XCTUnwrap(DevRoots.folders(home: home, defaults: defaults)
            .first { $0.url.lastPathComponent == "Clientes" })
        DevRoots.setExcluded(clientes, true, defaults: defaults)
        // Um clone novo direto em ~/Trabalho: agora ela é que vira pasta de projetos.
        try file("Trabalho/novo/.git/HEAD")
        let folders = DevRoots.folders(home: home, defaults: defaults)
        XCTAssertTrue(folders.contains { $0.url.lastPathComponent == "Trabalho" && !$0.excluded })
        XCTAssertTrue(folders.contains { $0.url.lastPathComponent == "Clientes" && $0.excluded })
        let found = DiskScanner.artifactCandidates(in: DevRoots.existing(home: home, defaults: defaults),
                                                   excluded: DevRoots.excludedPaths(defaults))
        XCTAssertTrue(found.isEmpty, found.map(\.path).description)
        XCTAssertTrue(DevRoots.isUnderExcluded(dir("Trabalho/Clientes/b/node_modules").path,
                                               DevRoots.excludedPaths(defaults)))
    }

    /// Revisão 1.19.0 (F3): a home inteira, a Library e pastas escondidas da home
    /// não entram (levariam ~/.gradle e os node_modules das extensões do editor).
    func testUserCannotAddHomeLibraryOrHiddenFolders() throws {
        defaults = TestDefaults.make("devroots")
        defer { TestDefaults.clear(defaults, "devroots") }
        for rel in [".gradle", "Library/Caches", "code"] { try fm.createDirectory(at: dir(rel), withIntermediateDirectories: true) }
        for refused in [home!, URL(fileURLWithPath: "/"), home.deletingLastPathComponent(), dir(".gradle"),
                        dir("Library/Caches"), URL(fileURLWithPath: "/Volumes/T7")] {
            XCTAssertFalse(DevRoots.add(refused, home: home, defaults: defaults), refused.path)
        }
        XCTAssertTrue(DevRoots.isAllowedFolder(URL(fileURLWithPath: "/Volumes/T7/code"), home: home))
        XCTAssertTrue(DevRoots.add(dir("code"), home: home, defaults: defaults))
        // Mesmo editados à mão nos defaults, não entram.
        defaults.set(DevRoots.added(defaults) + [home.path, dir(".gradle").path], forKey: Prefs.projectFoldersAdded)
        XCTAssertEqual(DevRoots.existing(home: home, defaults: defaults).map(\.lastPathComponent), ["code"])
    }

    /// Revisão 1.19.0 (F4): pasta de nuvem com sufixo (`Dropbox (Pessoal)`) não é detectada.
    func testCloudFoldersAreSkippedByPrefix() throws {
        defaults = TestDefaults.make("devroots")
        defer { TestDefaults.clear(defaults, "devroots") }
        try file("Dropbox (Pessoal)/app/package.json"); try file("OneDrive - Acme/app/package.json")
        try file("Nextcloud/app/package.json")
        XCTAssertTrue(DevRoots.existing(home: home, defaults: defaults).isEmpty)
    }

    /// Medidas novas de categorias que já existiam não viram alerta de crescimento.
    func testWiderSearchIsVersionedForGrowthAlerts() {
        XCTAssertEqual(SizeLog.versionKey("target"), SizeLog.artifactScopeKey)
        XCTAssertEqual(SizeLog.versionKey("node_modules"), SizeLog.artifactScopeKey)
        for cat in ["CursorAgentApp", "TempCursor"] {
            XCTAssertEqual(SizeLog.versionKey(cat), cat)
            XCTAssertEqual(AnalyticsCategory.sanitize(cat), cat)
        }
    }
}
