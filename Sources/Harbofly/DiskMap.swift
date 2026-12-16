import Foundation
import Darwin

// MARK: - Mapa do espaço (1.19)

/// Por que uma pasta ficou de fora do mapa. Toda pasta que o mapa não abre
/// aparece numa lista com o motivo: nunca some calada do total.
enum MapSkip: String, Sendable {
    /// iCloud Drive e provedores de nuvem (~/Library/CloudStorage, Mobile
    /// Documents): listar pode baixar arquivos ou travar no kernel.
    case cloud
    /// Dados de outros apps (~/Library/Containers, Group Containers): sem Acesso
    /// Total ao Disco, abrir dispara o pedido de permissão do macOS.
    case otherApps
    /// A medição parou de andar (provedor de nuvem morto) e foi abandonada.
    case stalled
}

/// Uma pasta ou arquivo do mapa, com o espaço que ocupa no disco.
///
/// Só entram como nó os itens a partir de um piso de tamanho; o resto de cada
/// pasta vira `otherBytes`. Medido em 2026-12-16 nesta máquina: a home tem 2,8
/// milhões de itens, e guardar um nó por arquivo custaria centenas de MB para
/// desenhar fatias que nem aparecem.
struct MapNode: Identifiable, Sendable {
    enum Status: Sendable, Equatable { case measured, pending, skipped(MapSkip) }
    enum Kind: Sendable { case folder, file, systemTemp, sharedTemp }

    var id: String { path }
    let name: String
    let path: String
    var kind: Kind
    /// Espaço alocado (`st_blocks × 512`), nunca o tamanho lógico: discos de VM
    /// e do Docker são esparsos (1,25 TB lógicos contra 197 GB alocados aqui).
    var bytes: Int64 = 0
    var files = 0
    /// Filhos acima do piso, do maior para o menor.
    var children: [MapNode] = []
    /// Itens abaixo do piso, somados.
    var otherBytes: Int64 = 0
    var otherCount = 0
    var status: Status = .measured
    /// Piso usado na medição deste nó (o detalhe abaixo dele está em `otherBytes`).
    var floor: Int64 = DiskMapBuilder.defaultFloor

    var isDirectory: Bool { kind != .file }

    /// Soma um filho medido: entra como nó se passar do piso, senão vai para
    /// "itens menores". Nó de pasta pulada fica sempre, para aparecer na lista.
    mutating func absorb(_ child: MapNode) {
        bytes += child.bytes
        files += child.files
        if child.bytes >= floor || child.status != .measured {
            children.append(child)
        } else {
            otherBytes += child.bytes
            otherCount += 1
        }
    }

    /// O nó em `path`, procurando a partir deste.
    func find(_ target: String) -> MapNode? {
        if path == target { return self }
        guard target.hasPrefix(path.hasSuffix("/") ? path : path + "/") else { return nil }
        for c in children where c.isDirectory {
            if let hit = c.find(target) { return hit }
        }
        return nil
    }

    /// Troca o nó em `target` por `node` e ajusta o total de cada pasta acima,
    /// para as fatias continuarem somando o todo. Devolve false se não achou.
    mutating func replace(_ target: String, with node: MapNode) -> Bool {
        if path == target {
            self = node
            return true
        }
        guard target.hasPrefix(path.hasSuffix("/") ? path : path + "/") else { return false }
        for i in children.indices where children[i].isDirectory {
            let before = children[i].bytes
            let filesBefore = children[i].files
            if children[i].replace(target, with: node) {
                bytes += children[i].bytes - before
                files += children[i].files - filesBefore
                children.sort { $0.bytes > $1.bytes }
                return true
            }
        }
        return false
    }

    /// Pastas puladas abaixo deste nó (com motivo), para a lista "não medido".
    func skipped() -> [MapNode] {
        var out: [MapNode] = []
        for c in children {
            if case .skipped = c.status { out.append(c) } else if c.isDirectory { out += c.skipped() }
        }
        return out
    }
}

/// A conta da medição. Cada item que o `fts` devolve termina em exatamente um
/// balde; se a soma não fecha com `enumerated`, o resultado não vale.
struct MapTally: Sendable, Equatable {
    var enumerated = 0
    var dirs = 0
    var files = 0
    var symlinks = 0
    /// Sockets, FIFOs, devices.
    var special = 0
    /// Pastas que o macOS não deixou ler (EPERM sem Acesso Total ao Disco).
    var unreadable = 0
    /// `stat` falhou ou ciclo de diretório.
    var errors = 0
    /// Subconjunto de `files`: hard link já contado (não soma de novo).
    var hardLinkRepeats = 0
    /// Medição interrompida (cancelada ou abandonada por travar).
    var interrupted = false

    /// Cada item caiu em exatamente um balde.
    var countCloses: Bool { dirs + files + symlinks + special + unreadable + errors == enumerated }
    var coverageOK: Bool { !interrupted && countCloses }

    mutating func add(_ o: MapTally) {
        enumerated += o.enumerated; dirs += o.dirs; files += o.files; symlinks += o.symlinks
        special += o.special; unreadable += o.unreadable; errors += o.errors
        hardLinkRepeats += o.hardLinkRepeats
        interrupted = interrupted || o.interrupted
    }
}

/// Contador de progresso e pedido de parada, compartilhado entre a thread que
/// mede e quem vigia. Um filho repassa as contagens ao pai (progresso total).
final class MapProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var stop = false
    private let parent: MapProgress?

    init(parent: MapProgress? = nil) { self.parent = parent }

    func tick(_ n: Int) {
        lock.lock(); count += n; lock.unlock()
        parent?.tick(n)
    }
    var entries: Int { lock.lock(); defer { lock.unlock() }; return count }
    func cancel() { lock.lock(); stop = true; lock.unlock() }
    var isCancelled: Bool {
        lock.lock(); let s = stop; lock.unlock()
        return s || (parent?.isCancelled ?? false)
    }
}

// MARK: - Medição de uma pasta

enum DiskMapBuilder {
    /// Piso da medição da home: abaixo de 1 MB o item vai para "itens menores".
    /// Com 200 GB, uma fatia visível no primeiro anel já passa de 200 MB; ao
    /// entrar numa pasta pequena, `DiskMapper.refine` mede de novo com piso menor.
    static let defaultFloor: Int64 = 1 << 20
    /// De quantos em quantos itens o progresso é publicado.
    private static let tickEvery = 64

    /// Mede `path` inteira sem seguir links nem cruzar para outro volume.
    static func measure(path: String, name: String? = nil, kind: MapNode.Kind = .folder,
                        floor: Int64 = defaultFloor, progress: MapProgress) -> (MapNode, MapTally) {
        var tally = MapTally()
        let rootName = name ?? (path as NSString).lastPathComponent
        var stack: [MapNode] = []
        var levels: [Int] = []
        var result: MapNode?
        var seenLinks = Set<InodeKey>()
        var sinceTick = 0

        func attach(_ node: MapNode) {
            if stack.isEmpty { result = node } else { stack[stack.count - 1].absorb(node) }
        }
        func blocks(_ st: stat) -> Int64 { Int64(st.st_blocks) * 512 }

        guard let cPath = strdup(path) else {
            tally.interrupted = true
            return (MapNode(name: rootName, path: path, kind: kind, status: .measured), tally)
        }
        defer { free(cPath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else {
            tally.enumerated = 1
            tally.errors = 1
            return (MapNode(name: rootName, path: path, kind: kind), tally)
        }
        defer { fts_close(fts) }

        while let ent = fts_read(fts) {
            sinceTick += 1
            if sinceTick >= tickEvery {
                progress.tick(sinceTick)
                sinceTick = 0
                if progress.isCancelled { tally.interrupted = true; break }
            }
            let e = ent.pointee
            let level = Int(e.fts_level)
            let info = Int32(e.fts_info)
            switch info {
            case FTS_D:
                tally.enumerated += 1
                let p = String(cString: e.fts_path)
                var node = MapNode(name: level == 0 ? rootName : (p as NSString).lastPathComponent,
                                   path: p, kind: level == 0 ? kind : .folder)
                node.floor = floor
                node.bytes = e.fts_statp.map { blocks($0.pointee) } ?? 0
                stack.append(node)
                levels.append(level)
            case FTS_DP:
                guard let top = levels.last, top == level else { continue }
                levels.removeLast()
                var node = stack.removeLast()
                node.children.sort { $0.bytes > $1.bytes }
                tally.dirs += 1
                attach(node)
            case FTS_DNR, FTS_ERR:
                if levels.last == level {
                    // Pasta aberta (FTS_D) que não deu para ler: fecha como pasta
                    // sem conteúdo medido. A conta é dela, não de um item novo.
                    levels.removeLast()
                    attach(stack.removeLast())
                } else {
                    tally.enumerated += 1
                }
                if info == FTS_DNR { tally.unreadable += 1 } else { tally.errors += 1 }
            case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                tally.enumerated += 1
                switch info {
                case FTS_F: tally.files += 1
                case FTS_DEFAULT: tally.special += 1
                default: tally.symlinks += 1
                }
                guard let stp = e.fts_statp else { continue }
                let st = stp.pointee
                var size = blocks(st)
                if info == FTS_F && st.st_nlink > 1
                    && !seenLinks.insert(InodeKey(dev: st.st_dev, ino: st.st_ino)).inserted {
                    size = 0
                    tally.hardLinkRepeats += 1
                }
                if stack.isEmpty {
                    var node = MapNode(name: rootName, path: path, kind: .file, bytes: size, files: 1)
                    node.floor = floor
                    result = node
                } else if info == FTS_F && size >= floor {
                    let p = String(cString: e.fts_path)
                    var node = MapNode(name: (p as NSString).lastPathComponent, path: p, kind: .file,
                                       bytes: size, files: 1)
                    node.floor = floor
                    stack[stack.count - 1].absorb(node)
                } else {
                    stack[stack.count - 1].bytes += size
                    stack[stack.count - 1].files += 1
                    stack[stack.count - 1].otherBytes += size
                    stack[stack.count - 1].otherCount += 1
                }
            default:
                // FTS_NS (stat falhou), FTS_DC (ciclo), FTS_ERR fora de pasta aberta.
                tally.enumerated += 1
                tally.errors += 1
            }
        }
        progress.tick(sinceTick)

        // Interrompida no meio: fecha as pastas abertas com o que já foi somado,
        // e a conta marca o resultado como incompleto.
        if !stack.isEmpty {
            tally.interrupted = true
            while var node = stack.popLast() {
                levels.removeLast()
                node.children.sort { $0.bytes > $1.bytes }
                attach(node)
            }
        }
        return (result ?? MapNode(name: rootName, path: path, kind: kind), tally)
    }
}

// MARK: - Plano da home

/// O que medir na home, dividido em partes independentes: cada pasta da home e
/// cada pasta da Library vira um trabalho próprio. Assim uma parte que trava
/// (provedor de nuvem morto) perde só ela, e o mapa vai aparecendo por partes.
struct DiskMapPlan: Sendable {
    struct Job: Sendable {
        let path: String
        let name: String
        let kind: MapNode.Kind
        /// Filho da Library (senão, filho direto da raiz).
        let inLibrary: Bool
    }

    let home: String
    var jobs: [Job] = []
    /// Pastas que o plano decidiu não abrir.
    var skipped: [(node: MapNode, inLibrary: Bool)] = []
    /// Arquivos soltos na home e na Library, já medidos.
    var homeFiles = MapNode(name: "", path: "", kind: .folder)
    var libraryFiles = MapNode(name: "", path: "", kind: .folder)
    var hasLibrary = false
    var tally = MapTally()

    static let cloudFolders: Set<String> = ["CloudStorage", "Mobile Documents"]
    static let otherAppsFolders: Set<String> = ["Containers", "Group Containers"]

    /// `fullDiskAccess`: com o acesso, Containers e Group Containers são medidos.
    /// `systemTemp`: pasta de temporários do usuário (/var/folders/…/T), fora da
    /// home; um usuário tinha 45 GB de cache do Cursor ali. `sharedTemp`: /tmp,
    /// onde a limpeza achou 8,2 GB nesta máquina (2026-12-16) que o mapa não via.
    static func make(home: String, fullDiskAccess: Bool, systemTemp: String?,
                     sharedTemp: String? = nil) -> DiskMapPlan {
        var plan = DiskMapPlan(home: home)
        plan.homeFiles = MapNode(name: (home as NSString).lastPathComponent, path: home, kind: .folder)
        let library = (home as NSString).appendingPathComponent("Library")
        plan.libraryFiles = MapNode(name: "Library", path: library, kind: .folder)

        for (name, isDir) in entries(of: home) {
            let path = (home as NSString).appendingPathComponent(name)
            if !isDir {
                plan.addLoose(path, into: \.homeFiles)
                continue
            }
            if name == "Library" {
                plan.hasLibrary = true
                plan.tally.enumerated += 1
                plan.tally.dirs += 1
                for (sub, subIsDir) in entries(of: library) {
                    let subPath = (library as NSString).appendingPathComponent(sub)
                    if !subIsDir {
                        plan.addLoose(subPath, into: \.libraryFiles)
                    } else if cloudFolders.contains(sub) {
                        plan.skip(subPath, name: sub, reason: .cloud, inLibrary: true)
                    } else if otherAppsFolders.contains(sub) && !fullDiskAccess {
                        plan.skip(subPath, name: sub, reason: .otherApps, inLibrary: true)
                    } else {
                        plan.jobs.append(Job(path: subPath, name: sub, kind: .folder, inLibrary: true))
                    }
                }
                continue
            }
            plan.jobs.append(Job(path: path, name: name, kind: .folder, inLibrary: false))
        }
        for (path, kind) in [(systemTemp, MapNode.Kind.systemTemp), (sharedTemp, .sharedTemp)] {
            guard let path, FileManager.default.fileExists(atPath: path) else { continue }
            plan.jobs.append(Job(path: path, name: (path as NSString).lastPathComponent,
                                 kind: kind, inLibrary: false))
        }
        return plan
    }

    private mutating func skip(_ path: String, name: String, reason: MapSkip, inLibrary: Bool) {
        skipped.append((MapNode(name: name, path: path, kind: .folder, status: .skipped(reason)), inLibrary))
        tally.enumerated += 1
        tally.dirs += 1
    }

    /// Arquivo (ou link) solto direto na home ou na Library.
    private mutating func addLoose(_ path: String, into key: WritableKeyPath<DiskMapPlan, MapNode>) {
        tally.enumerated += 1
        var st = stat()
        guard lstat(path, &st) == 0 else { tally.errors += 1; return }
        let mode = st.st_mode & S_IFMT
        if mode == S_IFLNK { tally.symlinks += 1 } else if mode == S_IFREG { tally.files += 1 } else { tally.special += 1 }
        let size = Int64(st.st_blocks) * 512
        if mode == S_IFREG && size >= DiskMapBuilder.defaultFloor {
            self[keyPath: key].absorb(MapNode(name: (path as NSString).lastPathComponent, path: path,
                                              kind: .file, bytes: size, files: 1))
        } else {
            self[keyPath: key].bytes += size
            self[keyPath: key].files += 1
            self[keyPath: key].otherBytes += size
            self[keyPath: key].otherCount += 1
        }
    }

    /// Nomes de uma pasta, com "é pasta de verdade" (link para pasta não conta).
    private static func entries(of dir: String) -> [(String, Bool)] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return [] }
        return names.sorted().map { name in
            var st = stat()
            let p = (dir as NSString).appendingPathComponent(name)
            let isDir = lstat(p, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
            return (name, isDir)
        }
    }

    /// Junta o que já foi medido (`done`, por índice de trabalho) numa árvore.
    /// Trabalho ainda sem resultado entra como fatia "medindo…" de tamanho zero.
    func assemble(_ done: [Int: MapNode]) -> MapNode {
        var library = libraryFiles
        var root = homeFiles
        for (i, job) in jobs.enumerated() {
            let node = done[i] ?? MapNode(name: job.name, path: job.path, kind: job.kind, status: .pending)
            if job.inLibrary { library.absorb(node) } else { root.absorb(node) }
        }
        for s in skipped {
            if s.inLibrary { library.absorb(s.node) } else { root.absorb(s.node) }
        }
        if hasLibrary {
            library.children.sort { $0.bytes > $1.bytes }
            root.absorb(library)
        }
        root.children.sort { $0.bytes > $1.bytes }
        return root
    }
}

// MARK: - Execução vigiada

enum DiskMapRunner {
    /// Medições em paralelo (I/O de disco; mais que isso disputa o SSD).
    static let parallelism = 4
    /// Sem nenhum item novo por esse tempo, a parte é abandonada. Pasta lenta de
    /// verdade continua andando; só um syscall preso fica parado tanto tempo.
    static let stallLimit: TimeInterval = 15

    /// Roda os trabalhos do plano e chama `onJob` a cada um que termina (em
    /// qualquer thread). Bloqueia até todos terminarem ou serem abandonados.
    static func run(_ plan: DiskMapPlan, progress: MapProgress,
                    onJob: @escaping @Sendable (Int, MapNode, MapTally) -> Void) {
        let slots = DispatchSemaphore(value: parallelism)
        let group = DispatchGroup()
        for (i, job) in plan.jobs.enumerated() {
            if progress.isCancelled { break }
            slots.wait()
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { slots.signal(); group.leave() }
                let (node, tally) = guarded(path: job.path, name: job.name, kind: job.kind,
                                            floor: DiskMapBuilder.defaultFloor, progress: progress)
                onJob(i, node, tally)
            }
        }
        group.wait()
    }

    /// Mede uma pasta numa thread vigiada. Se a contagem parar por `stallLimit`,
    /// devolve a pasta como pulada (`.stalled`): a thread presa fica parada até o
    /// syscall voltar (ou nunca), mas o mapa termina.
    static func guarded(path: String, name: String, kind: MapNode.Kind, floor: Int64,
                        progress: MapProgress, stallLimit: TimeInterval = stallLimit) -> (MapNode, MapTally) {
        let mine = MapProgress(parent: progress)
        let box = MapBox()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            box.set(DiskMapBuilder.measure(path: path, name: name, kind: kind, floor: floor, progress: mine))
            done.signal()
        }
        var last = -1
        var still: TimeInterval = 0
        while done.wait(timeout: .now() + 1) == .timedOut {
            let now = mine.entries
            if now != last { last = now; still = 0; continue }
            still += 1
            if still >= stallLimit {
                mine.cancel()
                var tally = MapTally()
                tally.interrupted = true
                return (MapNode(name: name, path: path, kind: kind, status: .skipped(.stalled)), tally)
            }
        }
        return box.get() ?? (MapNode(name: name, path: path, kind: kind, status: .skipped(.stalled)),
                             MapTally(interrupted: true))
    }
}

/// Resultado entregue de uma thread para outra.
private final class MapBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: (MapNode, MapTally)?
    func set(_ v: (MapNode, MapTally)) { lock.lock(); value = v; lock.unlock() }
    func get() -> (MapNode, MapTally)? { lock.lock(); defer { lock.unlock() }; return value }
}

// MARK: - Estado do mapa na UI

/// Dono do mapa: uma medição por vez, guardada enquanto o app estiver aberto
/// (o app fica aberto por dias; reabrir a aba mostra o último mapa na hora).
@MainActor
final class DiskMapper: ObservableObject {
    static let shared = DiskMapper()

    @Published private(set) var root: MapNode?
    @Published private(set) var measuring = false
    /// Itens percorridos até agora (progresso).
    @Published private(set) var entries = 0
    @Published private(set) var measuredAt: Date?
    @Published private(set) var tally = MapTally()
    /// Pastas sendo medidas de novo com mais detalhe.
    @Published private(set) var refining: Set<String> = []
    /// Muda a cada troca da árvore: chave barata para recalcular o desenho.
    @Published private(set) var revision = 0

    private var generation = 0
    private var progress: MapProgress?
    private var ticker: Timer?
    private var plan: DiskMapPlan?
    private var done: [Int: MapNode] = [:]
    private var jobsTally = MapTally()
    private var started = Date()

    /// Sem Acesso Total ao Disco o macOS esconde ~/Library/Safari (mesmo teste
    /// do analytics): é o sinal de que dá para abrir Containers sem pedido.
    nonisolated static var fullDiskAccess: Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: NSHomeDirectory() + "/Library/Safari")) != nil
    }

    /// Temporários do usuário (/private/var/folders/…/T), fora da home.
    nonisolated static var systemTemp: String {
        URL(fileURLWithPath: NSTemporaryDirectory()).resolvingSymlinksInPath().path
    }
    /// /tmp, compartilhado entre usuários (o que é de outro fica ilegível e conta).
    nonisolated static let sharedTemp = "/private/tmp"

    func measure() {
        guard !measuring else { return }
        generation += 1
        let gen = generation
        let progress = MapProgress()
        self.progress = progress
        measuring = true
        entries = 0
        done = [:]
        jobsTally = MapTally()
        started = Date()
        let home = NSHomeDirectory()
        let fda = Self.fullDiskAccess
        let temp = Self.systemTemp
        let shared = Self.sharedTemp
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.entries = progress.entries }
        }
        // O dono é único (`shared`) e vive o app inteiro: capturar forte é seguro.
        DispatchQueue.global(qos: .userInitiated).async {
            let plan = DiskMapPlan.make(home: home, fullDiskAccess: fda, systemTemp: temp, sharedTemp: shared)
            // Fila principal (FIFO): o começo, cada parte e o fim chegam em ordem.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.begin(plan, gen: gen) }
            }
            DiskMapRunner.run(plan, progress: progress) { i, node, tally in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.jobFinished(i, node, tally, gen: gen) }
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(gen: gen) }
            }
        }
    }

    func cancel() {
        guard measuring else { return }
        progress?.cancel()
        generation += 1
        measuring = false
        ticker?.invalidate()
    }

    /// Ao entrar numa pasta pequena cujo detalhe ficou abaixo do piso da home,
    /// mede só ela de novo com piso proporcional. Pasta grande já tem detalhe.
    func refine(_ node: MapNode) {
        let floor = Self.refinedFloor(node.bytes)
        guard !measuring, node.isDirectory, node.status == .measured, node.bytes > 0,
              node.otherBytes > node.bytes / 10, node.floor > floor,
              !refining.contains(node.path) else { return }
        refining.insert(node.path)
        let gen = generation
        let (path, name, kind) = (node.path, node.name, node.kind)
        DispatchQueue.global(qos: .userInitiated).async {
            let (fresh, tally) = DiskMapRunner.guarded(path: path, name: name, kind: kind,
                                                       floor: floor, progress: MapProgress())
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.refining.remove(path)
                    guard gen == self.generation, !tally.interrupted, fresh.status == .measured,
                          var root = self.root, root.replace(path, with: fresh) else { return }
                    self.root = root
                    self.revision += 1
                }
            }
        }
    }

    /// Piso para medir de novo uma pasta: ~1/4000 do tamanho dela (uma fatia de
    /// 0,1° já é invisível), nunca abaixo de um bloco.
    nonisolated static func refinedFloor(_ bytes: Int64) -> Int64 { max(4096, bytes / 4000) }

    private func begin(_ plan: DiskMapPlan, gen: Int) {
        guard gen == generation else { return }
        self.plan = plan
        root = plan.assemble(done)
        revision += 1
    }

    private func jobFinished(_ i: Int, _ node: MapNode, _ t: MapTally, gen: Int) {
        guard gen == generation, let plan else { return }
        done[i] = node
        jobsTally.add(t)
        root = plan.assemble(done)
        revision += 1
    }

    private func finish(gen: Int) {
        guard gen == generation, let plan else { return }
        var total = plan.tally
        total.add(jobsTally)
        tally = total
        entries = progress?.entries ?? entries
        measuring = false
        measuredAt = Date()
        ticker?.invalidate()
        let secs = Date().timeIntervalSince(started)
        let bucket = secs < 15 ? "lt15s" : secs < 30 ? "lt30s" : secs < 60 ? "lt60s" : secs < 120 ? "lt120s" : "gte120s"
        Analytics.uiChanged(kind: "map_measured", value: bucket)
    }
}
