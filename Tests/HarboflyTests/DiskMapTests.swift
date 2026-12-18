import XCTest
import SwiftUI
@testable import Harbofly

/// Mapa do espaço (1.19): a pizza tem de somar o que está no disco, sem perder
/// item calado e sem abrir o que pode travar ou pedir permissão.
final class DiskMapTests: XCTestCase {
    private var root: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        let raw = fm.temporaryDirectory.appendingPathComponent("diskmap-\(UUID().uuidString)")
        try fm.createDirectory(at: raw, withIntermediateDirectories: true)
        root = URL(fileURLWithPath: try XCTUnwrap(TempFiles.canonical(raw.path)), isDirectory: true)
    }

    override func tearDownWithError() throws {
        // Pasta sem permissão de leitura não sai com removeItem.
        if let en = fm.enumerator(atPath: root.path) {
            for case let rel as String in en {
                chmod(root.appendingPathComponent(rel).path, 0o755)
            }
        }
        try? fm.removeItem(at: root)
    }

    @discardableResult
    private func file(_ rel: String, bytes: Int) throws -> URL {
        let u = root.appendingPathComponent(rel)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x5A, count: bytes).write(to: u)
        return u
    }

    /// Soma independente do mapa: `lstat` de tudo, hard link uma vez só.
    private func allocated(_ dir: URL) -> Int64 {
        var total: Int64 = 0
        var seen = Set<InodeKey>()
        func add(_ path: String) {
            var st = stat()
            guard lstat(path, &st) == 0 else { return }
            if (st.st_mode & S_IFMT) == S_IFREG && st.st_nlink > 1
                && !seen.insert(InodeKey(dev: st.st_dev, ino: st.st_ino)).inserted { return }
            total += Int64(st.st_blocks) * 512
        }
        add(dir.path)
        if let en = fm.enumerator(atPath: dir.path) {
            for case let rel as String in en { add(dir.appendingPathComponent(rel).path) }
        }
        return total
    }

    private let mb = 1 << 20

    func testMeasureSumsAllocatedBytesAndClosesTheCount() throws {
        try file("big.bin", bytes: 3 * mb)
        try file("a/small1.txt", bytes: 100)
        try file("a/small2.txt", bytes: 5_000)
        try file("a/b/medium.bin", bytes: 2 * mb)
        try file("tiny/x.txt", bytes: 10)
        // Link para fora: não é seguido (senão o mapa somaria o disco inteiro).
        let outside = try file("../\(root.lastPathComponent)-outside.bin", bytes: 4 * mb)
        defer { try? fm.removeItem(at: outside) }
        try fm.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: outside)

        let (node, tally) = DiskMapBuilder.measure(path: root.path, progress: MapProgress())

        XCTAssertTrue(tally.coverageOK, "\(tally)")
        XCTAssertEqual(tally.files, 5)
        XCTAssertEqual(tally.symlinks, 1)
        XCTAssertEqual(tally.dirs, 4)   // raiz, a, a/b, tiny
        XCTAssertEqual(node.bytes, allocated(root))
        XCTAssertEqual(node.files, 6)   // 5 arquivos + o link
        // Acima do piso viram nó; `tiny` e os arquivinhos vão para "itens menores".
        XCTAssertEqual(node.children.map(\.name), ["big.bin", "a"])
        XCTAssertEqual(node.children.first?.kind, .file)
        XCTAssertEqual(node.otherCount, 2)   // tiny + link
        let a = try XCTUnwrap(node.find(root.appendingPathComponent("a").path))
        XCTAssertEqual(a.children.map(\.name), ["b"])
        XCTAssertEqual(a.otherCount, 2)
        XCTAssertEqual(node.bytes, node.children.reduce(0) { $0 + $1.bytes } + node.otherBytes,
                       "o que não virou fatia está em itens menores")
    }

    func testHardLinkCountsOnce() throws {
        let f = try file("one.bin", bytes: 2 * mb)
        try fm.linkItem(at: f, to: root.appendingPathComponent("two.bin"))
        let (node, tally) = DiskMapBuilder.measure(path: root.path, progress: MapProgress())
        XCTAssertTrue(tally.coverageOK)
        XCTAssertEqual(tally.hardLinkRepeats, 1)
        XCTAssertEqual(node.bytes, allocated(root))
        XCTAssertEqual(node.children.count, 1, "a segunda entrada do mesmo arquivo pesa zero")
    }

    /// Pasta que o macOS não deixa ler entra na conta como ilegível: não some.
    func testUnreadableFolderIsCountedNotLost() throws {
        try file("open/ok.bin", bytes: 2 * mb)
        try file("locked/secret.bin", bytes: 2 * mb)
        chmod(root.appendingPathComponent("locked").path, 0)
        let (node, tally) = DiskMapBuilder.measure(path: root.path, progress: MapProgress())
        XCTAssertTrue(tally.coverageOK, "\(tally)")
        XCTAssertEqual(tally.unreadable, 1)
        XCTAssertNotNil(node.find(root.appendingPathComponent("open").path))
    }

    func testCancelledMeasureIsMarkedIncomplete() throws {
        for i in 0..<300 { try file("d/\(i).txt", bytes: 10) }
        let progress = MapProgress()
        progress.cancel()
        let (_, tally) = DiskMapBuilder.measure(path: root.path, progress: progress)
        XCTAssertTrue(tally.interrupted)
        XCTAssertFalse(tally.coverageOK)
    }

    /// Nuvem nunca é aberta; dados de outros apps só com Acesso Total ao Disco.
    /// O que fica de fora aparece com o motivo.
    func testPlanSkipsCloudAndOtherAppsData() throws {
        try file("Library/Caches/c.bin", bytes: 2 * mb)
        try file("Library/CloudStorage/Drive/f.bin", bytes: 10)
        try file("Library/Mobile Documents/x/f.bin", bytes: 10)
        try file("Library/Containers/com.other/f.bin", bytes: 10)
        try file("Library/Group Containers/g.other/f.bin", bytes: 10)
        try file("Projects/p.bin", bytes: 2 * mb)
        try file("loose.txt", bytes: 10)

        let plan = DiskMapPlan.make(home: root.path, fullDiskAccess: false, systemTemp: nil)
        let jobNames = Set(plan.jobs.map(\.name))
        XCTAssertEqual(jobNames, ["Caches", "Projects"])
        let skipped = Dictionary(uniqueKeysWithValues: plan.skipped.map { ($0.node.name, $0.node.status) })
        XCTAssertEqual(skipped["CloudStorage"], .skipped(.cloud))
        XCTAssertEqual(skipped["Mobile Documents"], .skipped(.cloud))
        XCTAssertEqual(skipped["Containers"], .skipped(.otherApps))
        XCTAssertEqual(skipped["Group Containers"], .skipped(.otherApps))

        // /tmp entra como parte própria: a limpeza achou 8,2 GB ali que o mapa não via.
        let tmp = root.appendingPathComponent("shared-tmp")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        let withTmp = DiskMapPlan.make(home: root.appendingPathComponent("Projects").path,
                                       fullDiskAccess: false, systemTemp: nil, sharedTemp: tmp.path)
        XCTAssertEqual(withTmp.jobs.last?.kind, .sharedTemp)
        XCTAssertEqual(withTmp.jobs.last?.path, tmp.path)

        let withAccess = DiskMapPlan.make(home: root.path, fullDiskAccess: true, systemTemp: nil)
        XCTAssertTrue(withAccess.jobs.contains { $0.name == "Containers" })
        XCTAssertFalse(withAccess.skipped.contains { $0.node.name == "Containers" })
        XCTAssertTrue(withAccess.skipped.contains { $0.node.status == .skipped(.cloud) })
    }

    /// O plano montado soma o mesmo que medir a home de uma vez (sem as pastas
    /// puladas), e cada parte ainda não medida aparece como "medindo…".
    func testAssembledPlanMatchesDirectMeasure() throws {
        try file("Library/Caches/c.bin", bytes: 2 * mb)
        try file("Library/Logs/l.txt", bytes: 100)
        try file("Library/prefs.plist", bytes: 50)
        try file("Projects/p.bin", bytes: 3 * mb)
        try file("Projects/src/a.txt", bytes: 300)
        try file("loose.bin", bytes: 2 * mb)

        let plan = DiskMapPlan.make(home: root.path, fullDiskAccess: true, systemTemp: nil)
        let pending = plan.assemble([:])
        XCTAssertTrue(pending.find(root.appendingPathComponent("Projects").path)?.status == .pending)

        let lock = NSLock()
        nonisolated(unsafe) var done: [Int: MapNode] = [:]
        nonisolated(unsafe) var jobs = MapTally()
        DiskMapRunner.run(plan, progress: MapProgress()) { i, node, t in
            lock.lock(); done[i] = node; jobs.add(t); lock.unlock()
        }
        let tree = plan.assemble(done)
        var tally = plan.tally
        tally.add(jobs)
        let (direct, directTally) = DiskMapBuilder.measure(path: root.path, progress: MapProgress())

        XCTAssertTrue(tally.coverageOK, "\(tally)")
        // A raiz da home não é um item do plano (é o ponto de partida).
        XCTAssertEqual(tally.enumerated, directTally.enumerated - 1)
        XCTAssertEqual(tree.bytes + rootDirBlocks(), direct.bytes)
        XCTAssertEqual(tree.children.map(\.name), direct.children.map(\.name))
    }

    private func rootDirBlocks() -> Int64 {
        var st = stat()
        return lstat(root.path, &st) == 0 ? Int64(st.st_blocks) * 512 : 0
    }

    /// Medir de novo uma pasta com mais detalhe troca o nó e corrige os totais acima.
    func testReplaceAdjustsEveryFolderAbove() {
        var leaf = MapNode(name: "c", path: "/h/a/b/c", kind: .folder, bytes: 10)
        leaf.otherBytes = 10
        var b = MapNode(name: "b", path: "/h/a/b", kind: .folder, floor: 1)
        b.absorb(leaf)
        var a = MapNode(name: "a", path: "/h/a", kind: .folder, floor: 1)
        a.absorb(b)
        var root = MapNode(name: "h", path: "/h", kind: .folder, floor: 1)
        root.absorb(a)
        XCTAssertEqual(root.bytes, 10)

        var fresh = MapNode(name: "c", path: "/h/a/b/c", kind: .folder, bytes: 25, files: 3)
        fresh.children = [MapNode(name: "x", path: "/h/a/b/c/x", kind: .file, bytes: 25, files: 1)]
        XCTAssertTrue(root.replace("/h/a/b/c", with: fresh))
        XCTAssertEqual(root.bytes, 25)
        XCTAssertEqual(root.find("/h/a")?.bytes, 25)
        XCTAssertEqual(root.find("/h/a/b/c")?.children.first?.name, "x")
        XCTAssertFalse(root.replace("/h/zzz", with: fresh))
        XCTAssertFalse(root.replace("/hx/a", with: fresh), "prefixo de nome não é pasta-mãe")
    }

    // MARK: pizza

    private func sample() -> MapNode {
        var root = MapNode(name: "h", path: "/h", kind: .folder)
        root.floor = 1
        // Como numa medição real: o conteúdo pequeno de cada pasta está em otherBytes.
        for (n, b) in [("a", 50), ("b", 30), ("c", 20)] {
            root.absorb(MapNode(name: n, path: "/h/\(n)", kind: .folder, bytes: Int64(b),
                                otherBytes: Int64(b), otherCount: 3))
        }
        return root
    }

    func testSlicesAreProportionalAndClickable() throws {
        let all = Sunburst.segments(sample())
        // Pasta só com itens pequenos ganha, por fora, um anel de "itens menores".
        XCTAssertEqual(all.filter { $0.depth == 2 }.map(\.kind), [.other, .other, .other])
        let segs = all.filter { $0.depth == 1 }
        XCTAssertEqual(segs.map(\.path), ["/h/a", "/h/b", "/h/c"])
        XCTAssertEqual(segs[0].end - segs[0].start, 0.5, accuracy: 1e-9)
        XCTAssertEqual(segs[1].end - segs[1].start, 0.3, accuracy: 1e-9)
        XCTAssertEqual(segs[2].end, 1, accuracy: 1e-9)

        let size = CGSize(width: 300, height: 300)
        let (_, center, ring) = Sunburst.radii(size)
        let r = center + ring / 2   // meio do primeiro anel
        // Topo, um pouco à direita (sentido horário): primeira fatia.
        let p1 = CGPoint(x: 150 + r * sin(0.2), y: 150 - r * cos(0.2))
        XCTAssertEqual(Sunburst.hit(p1, in: size, segments: segs), .segment(segs[0]))
        // Logo à esquerda do topo: fim da volta, última fatia.
        let p3 = CGPoint(x: 150 - r * sin(0.2), y: 150 - r * cos(0.2))
        XCTAssertEqual(Sunburst.hit(p3, in: size, segments: segs), .segment(segs[2]))
        XCTAssertEqual(Sunburst.hit(CGPoint(x: 150, y: 150), in: size, segments: segs), .center)
        XCTAssertNil(Sunburst.hit(CGPoint(x: 1, y: 1), in: size, segments: segs))
    }

    func testTinyItemsJoinTheSmallerItemsSlice() {
        var root = MapNode(name: "h", path: "/h", kind: .folder)
        root.floor = 1
        root.absorb(MapNode(name: "big", path: "/h/big", kind: .folder, bytes: 10_000))
        root.absorb(MapNode(name: "dust", path: "/h/dust", kind: .file, bytes: 1))
        root.bytes += 40
        root.otherBytes += 40
        root.otherCount += 7
        let segs = Sunburst.segments(root).filter { $0.depth == 1 }
        XCTAssertEqual(segs.map(\.kind), [.node, .other])
        XCTAssertEqual(segs.last?.bytes, 41)
        XCTAssertEqual(segs.last?.count, 8)
    }

    // MARK: cores

    func testKnowledgeFindsOwnerAndWhatIsInside() {
        let k = MapKnowledge([
            CleanTarget(url: URL(fileURLWithPath: "/h/dev/app/node_modules"), detailKey: \.tempCursor,
                        tier: .safe, bytes: 700),
            CleanTarget(url: URL(fileURLWithPath: "/var/folders/xy/T/cursor"), detailKey: \.tempCursor,
                        tier: .caution, bytes: 300),
        ])
        XCTAssertEqual(k.owner(of: "/h/dev/app/node_modules/react")?.tier, .safe)
        XCTAssertNil(k.owner(of: "/h/dev/app"))
        XCTAssertEqual(k.inside("/h/dev")[.safe], 700)
        XCTAssertNil(k.inside("/h/de")[.safe], "prefixo de nome não é pasta-mãe")
        XCTAssertEqual(k.owner(of: "/private/var/folders/xy/T/cursor")?.tier, .caution,
                       "/var é link para /private/var: o mapa usa o caminho real")
    }

    /// A linha do espaço purgeável usa a home como endereço: no mapa ela pintava a
    /// pizza inteira de azul (visto na tela em 2026-12-16). Item da home ou acima
    /// dela não diz nada do conteúdo e fica de fora.
    func testHomeWideItemDoesNotPaintEverything() {
        let k = MapKnowledge([
            CleanTarget(url: URL(fileURLWithPath: "/h"), detailKey: \.tempCursor, tier: .info, bytes: 9_000),
            CleanTarget(url: URL(fileURLWithPath: "/"), detailKey: \.tempCursor, tier: .info, bytes: 9_000),
            CleanTarget(url: URL(fileURLWithPath: "/h/Library/Caches"), detailKey: \.tempCursor,
                        tier: .safe, bytes: 10),
        ], home: "/h")
        XCTAssertNil(k.owner(of: "/h"))
        XCTAssertNil(k.owner(of: "/h/Documents"))
        XCTAssertEqual(k.owner(of: "/h/Library/Caches/x")?.tier, .safe)
        XCTAssertEqual(k.inside("/h"), [.safe: 10])
    }

    /// Pasta conhecida pinta da cor do tier; pasta de arquivos do usuário fica cinza.
    func testSliceColorFollowsWhatCleanupKnows() {
        let known = MapKnowledge([
            CleanTarget(url: URL(fileURLWithPath: "/h/a"), detailKey: \.tempCursor, tier: .safe, bytes: 50),
        ])
        let root = sample()
        let segs = Sunburst.segments(root)
        let safe = MapPalette.color(for: segs[0], node: root.find("/h/a"), known: known)
        XCTAssertEqual(safe, MapPalette.color(MapPalette.rgb(.safe)))
        let user = MapPalette.color(for: segs[1], node: root.find("/h/b"), known: known)
        XCTAssertNotEqual(user, safe)
    }

    /// Pasta com itens de vários tiers puxa só para o que mais pesa: a mistura dos
    /// três dava um verde-acinzentado fora da legenda.
    func testFolderLeansToTheTierThatWeighsMost() {
        let known = MapKnowledge([
            CleanTarget(url: URL(fileURLWithPath: "/h/a/x"), detailKey: \.tempCursor, tier: .safe, bytes: 10),
            CleanTarget(url: URL(fileURLWithPath: "/h/a/y"), detailKey: \.tempCursor, tier: .info, bytes: 50),
        ], home: "/h")
        let root = sample()
        let seg = Sunburst.segments(root)[0]
        let full = MapNode(name: "a", path: "/h/a", kind: .folder, bytes: 50)
        // 50 de 50 em informativo: a fatia fica na cor do informativo, nada de verde.
        XCTAssertEqual(MapPalette.color(for: seg, node: full, known: known),
                       MapPalette.color(MapPalette.rgb(.info)))
    }

    // MARK: 2.1: itens aninhados, clones e disco inteiro

    /// Worktree informativo de 4,71 GB já inclui o `Tuist/.build` seguro de 3,9 GB:
    /// o detalhe somava os dois e a cor seguia o de fora (visto em 2026-12-16).
    func testNestedCleanupItemsAreCountedOnce() {
        let k = MapKnowledge([
            CleanTarget(url: URL(fileURLWithPath: "/h/dev/wt"), detailKey: \.tempCursor, tier: .info, bytes: 4710),
            CleanTarget(url: URL(fileURLWithPath: "/h/dev/wt/Tuist/.build"), detailKey: \.tempCursor,
                        tier: .safe, bytes: 3900),
        ], home: "/h")
        XCTAssertEqual(k.inside("/h/dev"), [.info: 810, .safe: 3900])
        XCTAssertEqual(k.owner(of: "/h/dev/wt/Tuist/.build/x")?.tier, .safe, "o item mais de dentro é o dono")
        XCTAssertEqual(k.owner(of: "/h/dev/wt/src")?.tier, .info)
    }

    /// "Application Support" da limpeza é o resto fora dos apps listados: o item de
    /// fora é menor que os de dentro, então não os inclui e os dois contam.
    func testOuterItemThatExcludesInnerOnesKeepsBoth() {
        let k = MapKnowledge([
            CleanTarget(url: URL(fileURLWithPath: "/h/Library/Application Support"), detailKey: \.tempCursor,
                        tier: .caution, bytes: 100),
            CleanTarget(url: URL(fileURLWithPath: "/h/Library/Application Support/Cursor"), detailKey: \.tempCursor,
                        tier: .safe, bytes: 500),
        ], home: "/h")
        XCTAssertEqual(k.inside("/h/Library"), [.caution: 100, .safe: 500])
    }

    /// No disco inteiro o centro é "/": tudo está dentro dele.
    func testDiskRootSeesEverythingInside() {
        let k = MapKnowledge([
            CleanTarget(url: URL(fileURLWithPath: "/opt/homebrew/cache"), detailKey: \.tempCursor, tier: .safe, bytes: 7),
        ], home: "/h")
        XCTAssertEqual(k.inside("/"), [.safe: 7])
    }

    /// Arquivo grande e fatia de volume são achados: o detalhe mostrava a pasta do
    /// centro ao passar o mouse num arquivo.
    func testFindReachesFilesAndVolumeSlices() {
        var r = MapNode(name: "d", path: "/", kind: .folder)
        r.floor = 1
        r.absorb(MapNode(name: "big.iso", path: "/big.iso", kind: .file, bytes: 10, files: 1))
        r.absorb(MapNode(name: "macOS", path: DiskMapPlan.systemSlicePath, kind: .systemVolume, bytes: 20))
        XCTAssertEqual(r.find("/big.iso")?.kind, .file)
        XCTAssertEqual(r.find(DiskMapPlan.systemSlicePath)?.kind, .systemVolume)
        XCTAssertEqual(r.find(DiskMapPlan.systemSlicePath)?.isDirectory, false)
    }

    private func blocks(_ path: String) -> Int64 {
        var st = stat()
        return lstat(path, &st) == 0 ? Int64(st.st_blocks) * 512 : 0
    }

    /// Três clones de 4 MB ocupam 4 MB, não 12: cada cópia conta a parte dela. Pelos
    /// blocos, 39 cópias do Chrome davam 63,5 GB e no máximo 7 eram reais.
    func testClonesShareTheirSpace() throws {
        let a = try file("clones/a.bin", bytes: 4 * mb)
        for n in ["b", "c"] {
            XCTAssertEqual(clonefile(a.path, root.appendingPathComponent("clones/\(n).bin").path, 0), 0)
        }
        let alloc = blocks(a.path)
        try XCTSkipIf(DiskMapBuilder.fairShare(path: a.path, allocated: alloc) == alloc,
                      "este volume não informa clones")
        let dir = root.appendingPathComponent("clones").path
        let (node, tally) = DiskMapBuilder.measure(path: dir, progress: MapProgress())
        XCTAssertTrue(tally.coverageOK, "\(tally)")
        XCTAssertEqual(tally.cloneFiles, 3)
        XCTAssertLessThanOrEqual(abs(node.bytes - blocks(dir) - alloc), 3, "divisão inteira: até 1 byte por cópia")
        XCTAssertLessThanOrEqual(abs(tally.cloneSharedBytes - 2 * alloc), 3)

        // Arquivo sem clone conta inteiro.
        let solo = try file("solo.bin", bytes: 2 * mb)
        XCTAssertEqual(DiskMapBuilder.fairShare(path: solo.path, allocated: blocks(solo.path)), blocks(solo.path))
    }

    /// A conta da parte de cada arquivo: clones dividem o que é comum; cópia
    /// alterada diz 1 na família e ainda divide o resto (nunca por menos de 2);
    /// comprimido diz 0 e conta os blocos (o APFS não sabe o que ele divide).
    func testFileShareRules() {
        XCTAssertEqual(DiskMapBuilder.share(allocated: 900, private: 900, refcount: 1), 900, "sem clone")
        XCTAssertEqual(DiskMapBuilder.share(allocated: 900, private: 0, refcount: 3), 300, "três clones iguais")
        XCTAssertEqual(DiskMapBuilder.share(allocated: 1000, private: 200, refcount: 1), 600, "cópia alterada")
        XCTAssertEqual(DiskMapBuilder.share(allocated: 1000, private: 0, refcount: 0), 1000, "comprimido")
        XCTAssertEqual(DiskMapBuilder.share(allocated: 1000, private: 5000, refcount: 2), 1000, "privado acima do alocado")
    }

    /// Disco inteiro: a home entra uma vez só (pelo plano dela, com as regras de
    /// nuvem), outra conta e as pastas do volume de dados entram como partes, e no
    /// fim o que o volume usa e o mapa não leu vira fatia própria: a pizza soma o
    /// que o contêiner usa.
    func testDiskPlanCountsHomeOnceAndClosesWithTheVolumes() throws {
        try file("Data/Users/me/Projects/p.bin", bytes: 2 * mb)
        try file("Data/Users/me/Library/CloudStorage/Drive/f.bin", bytes: 10)
        try file("Data/Users/other/x.bin", bytes: 1 * mb)
        try file("Data/Applications/App.app/bin", bytes: 3 * mb)
        try file("Data/loose.bin", bytes: 10)
        let data = root.appendingPathComponent("Data").path
        let home = data + "/Users/me"
        let v = DiskVolumes(name: "Disco", system: Int64(10 * mb), data: Int64(100 * mb), swap: Int64(2 * mb),
                            containerUsed: Int64(120 * mb), containerTotal: Int64(500 * mb))
        let plan = DiskMapPlan.makeDisk(home: home, fullDiskAccess: true, volumes: v,
                                        dataRoot: data, systemRoot: root.path)
        XCTAssertTrue(plan.homeInUsers)
        let jobs = Set(plan.jobs.map { "\($0.parent):\($0.name)" })
        XCTAssertTrue(jobs.isSuperset(of: ["users:other", "disk:Applications", "home:Projects"]), "\(jobs)")
        XCTAssertFalse(jobs.contains("users:me"), "a home não é medida duas vezes")
        XCTAssertFalse(plan.jobs.contains { $0.kind == .systemTemp || $0.kind == .sharedTemp },
                       "/private já inclui os temporários")
        XCTAssertTrue(plan.skipped.contains { $0.node.status == .skipped(.cloud) })

        let lock = NSLock()
        nonisolated(unsafe) var done: [Int: MapNode] = [:]
        nonisolated(unsafe) var jobsTally = MapTally()
        DiskMapRunner.run(plan, progress: MapProgress()) { i, node, t in
            lock.lock(); done[i] = node; jobsTally.add(t); lock.unlock()
        }
        var tally = plan.tally
        tally.add(jobsTally)
        XCTAssertTrue(tally.coverageOK, "\(tally)")

        XCTAssertNil(plan.assemble(done).find(DiskMapPlan.unmeasuredSlicePath),
                     "no meio da medição a fatia do não lido seria quase o disco todo")
        let tree = plan.assemble(done, finished: true)
        XCTAssertEqual(tree.path, root.path)
        XCTAssertEqual(tree.bytes, v.containerUsed)
        XCTAssertEqual(tree.find(DiskMapPlan.systemSlicePath)?.bytes, v.system)
        XCTAssertEqual(tree.find(DiskMapPlan.swapSlicePath)?.bytes, v.swap)
        XCTAssertEqual(tree.find(DiskMapPlan.otherVolumesSlicePath)?.bytes, Int64(8 * mb))
        let me = try XCTUnwrap(tree.find(home))
        XCTAssertGreaterThanOrEqual(me.bytes, Int64(2 * mb))
        XCTAssertNotNil(tree.find(data + "/Users/other"))

        // Medido mais que o volume diz usar (clone dividido com fora, por exemplo):
        // a fatia do não lido some em vez de ficar negativa.
        var tight = plan
        tight.volumes?.data = 1
        XCTAssertNil(tight.assemble(done, finished: true).find(DiskMapPlan.unmeasuredSlicePath))
    }

    /// Cada volume com o próprio uso: pelo `statfs` todo volume do APFS dava o uso
    /// do contêiner inteiro, e o mapa mostrava sistema, dados e memória virtual com
    /// 475 GB cada (visto em 2026-12-17).
    func testVolumesReportTheirOwnUse() throws {
        let v = try XCTUnwrap(DiskVolumes.current(), "disco de inicialização sem volume de sistema e de dados")
        XCTAssertGreaterThan(v.system, 0)
        XCTAssertGreaterThan(v.data, 0)
        XCTAssertLessThan(v.system, v.containerUsed)
        XCTAssertLessThanOrEqual(v.system + v.data + v.swap, v.containerUsed)
        XCTAssertLessThanOrEqual(v.containerUsed, v.containerTotal)
    }

    // MARK: 2.1.1: iCloud, pedido de permissão e o evento do mapa

    /// A política de não baixar da nuvem é da thread, e a thread do GCD é
    /// reaproveitada: a medição tem de devolver o valor que encontrou.
    func testMeasureRestoresTheThreadPolicy() throws {
        try file("p/a.bin", bytes: 10)
        let type = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
        let before = getiopolicy_np(type, IOPOL_SCOPE_THREAD)
        XCTAssertEqual(setiopolicy_np(type, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_ON), 0)
        defer { if before >= 0 { setiopolicy_np(type, IOPOL_SCOPE_THREAD, before) } }
        _ = DiskMapBuilder.measure(path: root.appendingPathComponent("p").path, progress: MapProgress())
        XCTAssertEqual(getiopolicy_np(type, IOPOL_SCOPE_THREAD), IOPOL_MATERIALIZE_DATALESS_FILES_ON)
    }

    /// Threads do GCD partem do valor padrão (0): é esse que tem de voltar.
    func testMeasureRestoresTheDefaultPolicy() throws {
        try file("q/a.bin", bytes: 10)
        let type = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
        let before = getiopolicy_np(type, IOPOL_SCOPE_THREAD)
        defer { if before >= 0 { setiopolicy_np(type, IOPOL_SCOPE_THREAD, before) } }
        XCTAssertEqual(setiopolicy_np(type, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_DEFAULT), 0)
        _ = DiskMapBuilder.measure(path: root.appendingPathComponent("q").path, progress: MapProgress())
        XCTAssertEqual(getiopolicy_np(type, IOPOL_SCOPE_THREAD), IOPOL_MATERIALIZE_DATALESS_FILES_DEFAULT)
    }

    /// Desktop, Documents e Downloads da home esperam o pedido de permissão do
    /// macOS; o resto desiste no limite de sempre.
    func testProtectedFoldersWaitLonger() throws {
        try file("Documents/d.txt", bytes: 10)
        try file("Projects/p.txt", bytes: 10)
        try file("Library/Documents/x.txt", bytes: 10)
        let plan = DiskMapPlan.make(home: root.path, fullDiskAccess: true, systemTemp: nil)
        func limit(_ name: String, _ parent: DiskMapPlan.Parent) -> TimeInterval? {
            plan.jobs.first { $0.name == name && $0.parent == parent }.map(plan.stallLimit(for:))
        }
        XCTAssertEqual(limit("Documents", .home), DiskMapPlan.protectedStallLimit)
        XCTAssertEqual(limit("Projects", .home), DiskMapRunner.stallLimit)
        XCTAssertEqual(limit("Documents", .library), DiskMapRunner.stallLimit, "só as pastas da home")
    }

    /// No analytics, só nomes padrão de pasta: o resto vira "other", e conta de
    /// outra pessoa vira "other_account" (o nome dela nunca sai).
    func testReportNamesOnlyStandardFolders() {
        let h = "/Users/me"
        XCTAssertEqual(MapReport.folderLabel("/Users/me/Documents", home: h), "Documents")
        XCTAssertEqual(MapReport.folderLabel("/Users/me/Library/Caches", home: h), "Library")
        XCTAssertEqual(MapReport.folderLabel("/Users/me/clienteX-projetos", home: h), "other")
        XCTAssertEqual(MapReport.folderLabel("/Applications", home: h), "Applications")
        XCTAssertEqual(MapReport.folderLabel("/System/Volumes/Data/System/Library", home: h), "System")
        XCTAssertEqual(MapReport.folderLabel("/Users/nadja", home: h), "other_account")
        XCTAssertEqual(MapReport.folderLabel("/algo", home: h), "other")
    }

    /// O evento diz o que ficou de fora e por quê, sem caminho nem nome pessoal.
    func testReportSaysWhatWasLeftOutWithoutPaths() {
        var r = MapNode(name: "me", path: "/Users/me", kind: .folder)
        r.absorb(MapNode(name: "Documents", path: "/Users/me/Documents", kind: .folder, status: .skipped(.stalled)))
        r.absorb(MapNode(name: "clienteX", path: "/Users/me/clienteX", kind: .folder, status: .skipped(.stalled)))
        r.absorb(MapNode(name: "CloudStorage", path: "/Users/me/Library/CloudStorage", kind: .folder,
                         status: .skipped(.cloud)))
        r.absorb(MapNode(name: "Projects", path: "/Users/me/Projects", kind: .folder, bytes: 3_000_000_000))
        var t = MapTally(enumerated: 10, dirs: 4, files: 6)
        t.cloneSharedBytes = 2_500_000_000
        let report = MapReport(scope: .home, seconds: 42, tally: t, root: r, home: "/Users/me")
        let p = report.parameters
        XCTAssertEqual(p["scope"], "home")
        XCTAssertEqual(p["state"], "incomplete")
        XCTAssertEqual(p["reason"], "cloud,stalled")
        XCTAssertEqual(p["list"], "Documents,other")
        XCTAssertEqual(p["mode"], "lt60s")
        XCTAssertEqual(report.metrics["gb_clones"], 2.5)
        XCTAssertEqual(report.gb, 3)
        for (k, v) in p {
            XCTAssertFalse(v.contains("/") || v.contains("~") || v.contains("@"), "\(k)=\(v)")
            XCTAssertLessThanOrEqual(v.count, 100)
            XCTAssertFalse(v.contains("clienteX"), "nome de pasta do usuário não sai")
        }
    }

    // MARK: 2.1.1: o mapa fica salvo

    /// A última medição volta do disco igual: ao abrir o app, o mapa aparece na
    /// hora em vez de medir de novo.
    func testSavedMapComesBackTheSame() throws {
        var r = MapNode(name: "Disco", path: "/", kind: .folder)
        r.floor = 1
        var users = MapNode(name: "Users", path: "/Users", kind: .folder)
        users.floor = 1
        users.absorb(MapNode(name: "me", path: "/Users/me", kind: .folder, bytes: 500, files: 9))
        users.absorb(MapNode(name: "CloudStorage", path: "/Users/me/Library/CloudStorage", kind: .folder,
                             status: .skipped(.cloud)))
        r.absorb(users)
        r.absorb(MapNode(name: "macOS", path: DiskMapPlan.systemSlicePath, kind: .systemVolume, bytes: 300))
        var t = MapTally(enumerated: 12, dirs: 4, files: 8)
        t.cloneSharedBytes = 77
        let v = DiskVolumes(name: "Disco", system: 300, data: 900, swap: 0, containerUsed: 1200, containerTotal: 5000)
        let snap = MapSnapshot(root: r, tally: t, at: Date(timeIntervalSince1970: 1_800_000_000), volumes: v)
        let dir = root.appendingPathComponent("store")
        MapStore.save(snap, scope: .disk, in: dir)

        let back = try XCTUnwrap(MapStore.load(.disk, in: dir))
        XCTAssertEqual(back.tally, t)
        XCTAssertEqual(back.volumes, v)
        XCTAssertEqual(back.at, snap.at)
        XCTAssertEqual(back.root.bytes, r.bytes)
        XCTAssertEqual(back.root.find("/Users/me")?.files, 9)
        XCTAssertEqual(back.root.find("/Users/me/Library/CloudStorage")?.status, .skipped(.cloud))
        XCTAssertEqual(back.root.find(DiskMapPlan.systemSlicePath)?.isVolumeSlice, true)
        XCTAssertNil(MapStore.load(.home, in: dir), "cada escopo no seu arquivo")
    }

    /// Arquivo de outro formato (ou estragado) é ignorado: o mapa mede de novo.
    func testSavedMapOfAnotherFormatIsIgnored() throws {
        let dir = root.appendingPathComponent("store")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let old = try XCTUnwrap((Data(#"{"version": 0, "snapshot": {}}"#.utf8) as NSData).compressed(using: .lzfse))
        try (old as Data).write(to: MapStore.url(.home, in: dir))
        XCTAssertNil(MapStore.load(.home, in: dir))
        try Data("não é json".utf8).write(to: MapStore.url(.disk, in: dir))
        XCTAssertNil(MapStore.load(.disk, in: dir))
        XCTAssertTrue(MapStore.loadAll(in: root.appendingPathComponent("nada")).isEmpty)
    }

    /// `harbofly map /tmp` dava "Zero KB" com a conta fechada: o caminho perdia o
    /// /private e o mapa media o link.
    func testCLIPathKeepsThePrivatePrefix() {
        XCTAssertEqual(DiskMapper.resolve("/tmp"), "/private/tmp")
        XCTAssertEqual(DiskMapper.resolve("/var"), "/private/var")
        XCTAssertNil(DiskMapper.resolve("/nao/existe/\(UUID().uuidString)"))
    }
}
