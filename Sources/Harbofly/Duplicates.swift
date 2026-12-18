import Foundation
import CryptoKit

// MARK: - Progresso

/// Fase corrente do pipeline de detecção. Estruturado (não string) pra UI e CLI
/// localizarem/formatarem por conta própria — o motor fica agnóstico de idioma.
enum DupPhase: Equatable {
    case listing                        // fase 0: enumerar
    case comparing(candidates: Int)     // fase 2: hash parcial (pontas)
    case hashing(done: Int, total: Int) // fase 3: SHA-256 completo (determinístico)
    case verifying                      // fase 4: byte-a-byte

    /// Passo no pipeline de 4 fases (pra UI mostrar "3/4").
    var step: Int {
        switch self {
        case .listing: return 1
        case .comparing: return 2
        case .hashing: return 3
        case .verifying: return 4
        }
    }
    static let total = 4
}

// MARK: - Model

/// Identidade física de um arquivo. Mesmo `(dev, ino)` = mesma cópia em disco
/// (hardlink), e apagar uma das pontas não libera byte nenhum.
struct InodeKey: Hashable { let dev: Int32; let ino: UInt64 }

/// Um arquivo já medido, antes de qualquer leitura de conteúdo. Produzido tanto
/// pela varredura do painel Duplicatas quanto pelo indexador de volumes.
struct FileEntry {
    let url: URL
    let size: Int64
    let mtime: Date
    let inode: InodeKey
}

/// Um arquivo dentro de um grupo de duplicatas.
struct DuplicateFile: Identifiable {
    let id = UUID()
    let url: URL
    let size: Int64
    let modified: Date
    /// O "keeper": a cópia que fica. Os demais do grupo são candidatos a apagar.
    var isKeeper = false
}

/// Conjunto de arquivos com conteúdo byte-a-byte idêntico (sempre >= 2).
struct DuplicateGroup: Identifiable {
    let id = UUID()
    let size: Int64
    /// SHA-256 hex do conteúdo (compartilhado por todos do grupo).
    let hash: String
    /// keeper primeiro, depois os candidatos a apagar.
    var files: [DuplicateFile]
    /// Volumes (st_dev) onde esse conteúdo aparece. Mais de um = a cópia existe
    /// em outro disco, que é o caso que interessa ao modo "Discos".
    var devs: Set<Int32> = []

    /// Espaço recuperável = (n-1) × tamanho (apaga tudo menos o keeper).
    var reclaimable: Int64 { size * Int64(max(0, files.count - 1)) }
    var removable: [DuplicateFile] { files.filter { !$0.isKeeper } }
    /// Cópias que sobram depois de apagar `n` arquivos deste grupo.
    func copiesAfterRemoving(_ n: Int) -> Int { max(0, files.count - n) }
}

/// Quem fica quando o mesmo conteúdo aparece em mais de um lugar.
enum KeeperPolicy {
    /// Comportamento histórico do painel Duplicatas: pasta mais canônica
    /// (Documents > Pictures > resto > Desktop > Downloads), evita Lixeira e
    /// nomes de cópia, depois mais antigo, depois caminho mais curto.
    case canonicalFolder
    /// Mantém qualquer cópia que **não** esteja neste conjunto de caminhos. É a
    /// política de "liberar este disco": o keeper fica em outro lugar, qualquer
    /// que seja.
    ///
    /// O conjunto é de caminhos exatos, vindo da varredura do próprio escopo —
    /// não um prefixo. Prefixo mente: `FileManager` devolve `/private/tmp/x`
    /// para uma raiz dada como `/tmp/x`, enquanto `resolvingSymlinksInPath()`
    /// normaliza na direção contrária (`/private/tmp` → `/tmp`), e aí nenhum
    /// lado reconhece o outro. Pertencimento a conjunto não tem esse furo.
    case avoidPaths(Set<String>)

    static func devOf(_ url: URL) -> Int32? {
        var st = stat()
        guard stat(url.path, &st) == 0 else { return nil }
        return st.st_dev
    }
}

/// Resultado de uma rodada do pipeline, com a contabilidade que a porta de
/// cobertura precisa: arquivo ilegível não pode desaparecer em silêncio.
struct DuplicateRun {
    var groups: [DuplicateGroup] = []
    /// Arquivos que entraram no hash completo e falharam na leitura.
    var hashErrors = 0
    /// Mesmo SHA-256 e bytes diferentes. Em teoria impossível; se aparecer,
    /// é sinal de hardware ruim ou volume mentindo, e precisa ser visto.
    var verifyMismatches = 0
}

// MARK: - Scanner

/// Detector de arquivos duplicados por CONTEÚDO (não por nome). Pipeline em 4
/// fases, cada uma barata o suficiente pra só passar o candidato adiante:
///   1. agrupa por tamanho exato          (elimina ~tudo sem ler byte)
///   2. hash parcial (cabeça+cauda 16KB)  (divide grupos de mesmo tamanho)
///   3. SHA-256 completo (streaming, HW)  (colisão ~2^-256)
///   4. verificação byte-a-byte           (garantia absoluta antes de apagar)
/// Nunca apaga a última cópia de um grupo; ignora symlinks, hardlinks (mesmo
/// inode = mesma cópia física), bundles, e internos de VCS/deps.
final class DuplicateScanner: ObservableObject {
    @Published var groups: [DuplicateGroup] = []
    @Published var scanning = false
    @Published var phase: DupPhase?
    @Published var deleting = false
    @Published var deletingDone = 0
    @Published var deletingTotal = 0
    @Published var lastFreedBytes: Int64 = 0
    @Published var justFinished = false
    /// Resultado da última troca por clone: (clonados, não trocados, bytes medidos).
    @Published var lastCloneSummary: (cloned: Int, notCloned: Int, freed: Int64)? = nil
    /// Cópias que a última remoção deixou no lugar (original sumiu ou algo mudou).
    @Published var lastDeleteKept = 0

    var totalReclaimable: Int64 { groups.reduce(0) { $0 + $1.reclaimable } }

    // Config
    private let minSize: Int64 = 4 * 1024            // ignora ruído < 4 KB
    private let partialChunk = 16 * 1024             // cabeça+cauda no hash parcial
    private let streamChunk = 1 * 1024 * 1024        // 1 MB no hash completo/verify
    private let junkNames: Set<String> = [".DS_Store", ".localized"]
    /// Diretórios que NÃO entram: apagar um objeto idêntico aqui corromperia
    /// um repo/dependência. Confiança > completude.
    private let skipDirs: Set<String> = [
        ".git", "node_modules", ".Trash", ".build", "DerivedData",
        "Pods", ".venv", "venv", "__pycache__",
    ]

    // MARK: API (assíncrona, pra UI)

    func scan(roots: [URL]) {
        guard !scanning, !deleting else { return }
        scanning = true
        groups = []
        lastCloneSummary = nil
        lastDeleteKept = 0
        let startedAt = Date()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let found = self.findDuplicates(roots: roots) { p in
                DispatchQueue.main.async { self.phase = p }
            }
            let ms = Int(Date().timeIntervalSince(startedAt) * 1000)
            let reclaimable = found.reduce(Int64(0)) { $0 + $1.reclaimable }
            DispatchQueue.main.async {
                self.groups = found
                self.scanning = false
                self.phase = nil
                Analytics.duplicatesScanned(groups: found.count, reclaimableBytes: reclaimable, durationMs: ms)
            }
        }
    }

    /// Por que uma cópia não pode sair agora (nil = pode).
    enum DeleteBlock: String { case noOriginal, originalMissing, cloudOnly, changed }

    /// Confere tudo de novo logo antes de remover uma cópia. A busca pode ser de
    /// dias atrás (o scanner vive enquanto o app está aberto): o original pode ter
    /// sido apagado ou movido, e a cópia, editada. Sem isso, apagar o original no
    /// Finder e depois confirmar levava a última cópia (revisão de segurança,
    /// 2026-12-17). O clone já conferia; agora a remoção confere igual.
    static func recheck(copy: URL, keeper: URL, expectedSize: Int64) -> DeleteBlock? {
        func info(_ url: URL) -> stat? {
            var st = stat()
            return lstat(url.path, &st) == 0 ? st : nil
        }
        guard let k = info(keeper), k.st_mode & S_IFMT == S_IFREG, Int64(k.st_size) == expectedSize
        else { return .originalMissing }
        guard let c = info(copy), c.st_mode & S_IFMT == S_IFREG, Int64(c.st_size) == expectedSize
        else { return .changed }
        // Só na nuvem: conferir faria baixar. Sem conferir, não apaga.
        if NoCloudDownloads.isCloudOnly(k) || NoCloudDownloads.isCloudOnly(c) { return .cloudOnly }
        return APFSClone.bytesEqual(keeper, copy) ? nil : .changed
    }

    /// Original de cada cópia, pelo grupo em que ela está.
    private func keeperOf() -> [UUID: URL] {
        var out: [UUID: URL] = [:]
        for g in groups {
            guard let k = g.files.first(where: { $0.isKeeper }) else { continue }
            for f in g.files where !f.isKeeper { out[f.id] = k.url }
        }
        return out
    }

    /// Move os arquivos (nunca keepers) pra Lixeira (ou apaga de vez), cada um só
    /// depois de `recheck`. Dissolve grupos que ficarem com < 2 arquivos.
    func delete(_ files: [DuplicateFile], permanently: Bool) {
        let keepers = keeperOf()
        let removable = files.filter { !$0.isKeeper }   // guard: keeper nunca sai
        guard !removable.isEmpty else { return }
        deleting = true
        deletingDone = 0
        deletingTotal = removable.count
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            var freed: Int64 = 0
            var deleted = Set<UUID>()
            var kept = 0
            var firstBlock: DeleteBlock?
            for f in removable {
                let block = keepers[f.id].map { Self.recheck(copy: f.url, keeper: $0, expectedSize: f.size) }
                    ?? .noOriginal
                if let block {
                    kept += 1
                    if firstBlock == nil { firstBlock = block }
                } else {
                    let ok = permanently
                        ? (try? FileManager.default.removeItem(at: f.url)) != nil
                        : (try? FileManager.default.trashItem(at: f.url, resultingItemURL: nil)) != nil
                    if ok { freed += f.size; deleted.insert(f.id) }
                }
                DispatchQueue.main.async { self.deletingDone += 1 }
            }
            let freedFinal = freed
            let keptFinal = kept
            let blockFinal = firstBlock
            DispatchQueue.main.async {
                self.lastDeleteKept = keptFinal
                if let blockFinal { Analytics.failure("duplicates", reason: blockFinal.rawValue, count: keptFinal) }
                self.groups = self.groups.compactMap { g in
                    var g = g
                    g.files.removeAll { deleted.contains($0.id) }
                    return g.files.count >= 2 ? g : nil
                }
                CleanLog.record(bytes: freedFinal, count: deleted.count,
                                byCategory: ["duplicates": freedFinal], source: .duplicates)
                Analytics.duplicatesDeleted(mode: permanently ? "permanent" : "trash",
                                            freedBytes: freedFinal, count: deleted.count)
                self.lastFreedBytes = freedFinal
                self.deleting = false
                self.justFinished = true
            }
        }
    }

    /// "Liberar sem apagar": troca cada cópia por um clone APFS do original do
    /// grupo (ver APFSClone). Nada some do disco nem vai pra Lixeira. O
    /// liberado é MEDIDO pelo espaço livre do volume antes/depois, não estimado
    /// — uma cópia que já era clone não libera nada, e isso aparece no número.
    func cloneReplace(_ files: [DuplicateFile]) {
        let keepers = keeperOf()
        let jobs = files.filter { !$0.isKeeper }.compactMap { f in keepers[f.id].map { (f, $0) } }
        guard !jobs.isEmpty else { return }
        deleting = true
        deletingDone = 0
        deletingTotal = jobs.count
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let volume = jobs[0].0.url.deletingLastPathComponent()
            let freeBefore = APFSClone.freeBytes(volume)
            var cloned = Set<UUID>()
            var skipped = 0, failed = 0
            var firstProblem: String? = nil
            for (f, keeper) in jobs {
                switch APFSClone.replaceWithClone(copy: f.url, keeper: keeper, expectedSize: f.size) {
                case .cloned: cloned.insert(f.id)
                case .skipped(let why): skipped += 1; if firstProblem == nil { firstProblem = why }
                case .failed(let why): failed += 1; if firstProblem == nil { firstProblem = why }
                }
                DispatchQueue.main.async { self.deletingDone += 1 }
            }
            let estimated = jobs.filter { cloned.contains($0.0.id) }.reduce(Int64(0)) { $0 + $1.0.size }
            // Medido no volume inteiro: outro processo gravando/apagando no meio
            // distorce. Limita ao teto possível (soma das cópias clonadas).
            let measured = min(estimated, max(0, APFSClone.freeBytes(volume) - freeBefore))
            DispatchQueue.main.async {
                // Cópia clonada some da lista: o grupo já não ocupa espaço extra.
                self.groups = self.groups.compactMap { g in
                    var g = g
                    g.files.removeAll { cloned.contains($0.id) }
                    return g.files.count >= 2 ? g : nil
                }
                CleanLog.record(bytes: measured, count: cloned.count, byCategory: ["duplicates_clone": measured], source: .clone)
                Analytics.duplicatesCloned(count: cloned.count, skipped: skipped, failed: failed,
                                           estimatedBytes: estimated, measuredBytes: measured)
                if skipped + failed > 0 { Analytics.failure("clone", reason: firstProblem) }
                self.lastFreedBytes = measured
                self.lastCloneSummary = (cloned.count, skipped + failed, measured)
                self.deleting = false
                self.justFinished = true
            }
        }
    }

    // MARK: Núcleo síncrono (compartilhado UI + CLI)

    func findDuplicates(roots: [URL], progress: (DupPhase) -> Void = { _ in }) -> [DuplicateGroup] {
        // Fase 0 — enumerar.
        progress(.listing)
        var entries: [FileEntry] = []
        for root in roots {
            enumerate(root) { entries.append($0) }
        }
        return run(entries: entries, policy: .canonicalFolder, progress: progress).groups
    }

    /// Núcleo do pipeline sobre entradas **já enumeradas**. O modo "Discos" varre
    /// cada volume uma única vez (com contabilidade por motivo de descarte) e
    /// reusa a lista aqui, em vez de andar no disco de novo — a diferença entre
    /// um e dois passeios num HD de 4 TB não é detalhe.
    func run(entries: [FileEntry], policy: KeeperPolicy,
             progress: (DupPhase) -> Void = { _ in }) -> DuplicateRun {
        var out = DuplicateRun()

        // Fase 1 — agrupa por tamanho, deduplicando hardlink por (dev, inode):
        // mesmo inode = uma cópia física só, apagar não libera nada.
        var bySize: [Int64: [FileEntry]] = [:]
        var seenInodes = Set<InodeKey>()
        for e in entries {
            guard seenInodes.insert(e.inode).inserted else { continue }
            bySize[e.size, default: []].append(e)
        }
        let sizeGroups = bySize.values.filter { $0.count >= 2 }
        guard !sizeGroups.isEmpty else { return out }

        // Fase 2 — hash parcial (cabeça+cauda).
        progress(.comparing(candidates: sizeGroups.reduce(0) { $0 + $1.count }))
        var byPartial: [String: [FileEntry]] = [:]
        for group in sizeGroups {
            for e in group {
                let key = "\(e.size):\(partialHash(e.url, size: e.size))"
                byPartial[key, default: []].append(e)
            }
        }
        let partialFlat = byPartial.values.filter { $0.count >= 2 }.flatMap { $0 }
        guard !partialFlat.isEmpty else { return out }

        // Fase 3 — SHA-256 completo (streaming, concorrente). Progresso
        // determinístico: cada arquivo terminado avança o contador. Emite no
        // máx ~100 vezes (step = total/100) pra não inundar main queue/stderr.
        // Falha de leitura é CONTADA, não engolida: num volume externo com
        // permissão torta, "desapareceu" viraria "verificado" sem aviso.
        let total = partialFlat.count
        progress(.hashing(done: 0, total: total))
        var byFull: [String: [FileEntry]] = [:]
        var done = 0
        var errors = 0
        let step = max(1, total / 100)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: total) { i in
            let e = partialFlat[i]
            let h = self.fullHash(e.url)
            lock.lock()
            if let h { byFull[h, default: []].append(e) } else { errors += 1 }
            done += 1
            if done % step == 0 || done == total { progress(.hashing(done: done, total: total)) }
            lock.unlock()
        }
        out.hashErrors = errors
        let fullGroups = byFull.filter { $0.value.count >= 2 }

        // Fase 4 — verificação byte-a-byte contra o keeper (garantia absoluta).
        progress(.verifying)
        var result: [DuplicateGroup] = []
        for (hash, group) in fullGroups {
            let ranked = group.sorted { keeperRank($0, policy) < keeperRank($1, policy) }
            let keeper = ranked[0]
            var confirmed = [keeper]
            for e in ranked.dropFirst() {
                if bytesEqual(keeper.url, e.url) { confirmed.append(e) }
                else { out.verifyMismatches += 1 }
            }
            guard confirmed.count >= 2 else { continue }
            var files = confirmed.map {
                DuplicateFile(url: $0.url, size: $0.size, modified: $0.mtime)
            }
            files[0].isKeeper = true
            result.append(DuplicateGroup(size: keeper.size, hash: hash, files: files,
                                         devs: Set(confirmed.map { $0.inode.dev })))
        }
        result.sort { $0.reclaimable > $1.reclaimable }
        out.groups = result
        return out
    }

    // MARK: private

    private func enumerate(_ root: URL, _ emit: (FileEntry) -> Void) {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey,
                                         .isPackageKey, .isDirectoryKey]
        guard let en = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: Array(keys),
            options: [], errorHandler: { _, _ in true }
        ) else { return }
        for case let url as URL in en {
            guard let rv = try? url.resourceValues(forKeys: keys) else { continue }
            if rv.isDirectory == true {
                if rv.isPackage == true || skipDirs.contains(url.lastPathComponent) {
                    en.skipDescendants()
                }
                continue
            }
            if rv.isSymbolicLink == true || rv.isRegularFile != true { continue }
            let name = url.lastPathComponent
            if name.hasPrefix("._") || junkNames.contains(name) { continue }
            // Arquivo só na nuvem (Mesa e Documentos no iCloud): não ocupa o disco,
            // e ler o começo para comparar fazia o macOS baixá-lo. Numa busca em
            // 2026-12-17, 12 arquivos (~42 MB) do Desktop foram baixados assim.
            guard let s = statOf(url.path), s.size >= minSize, !s.cloudOnly else { continue }
            emit(FileEntry(url: url, size: s.size, mtime: s.mtime,
                           inode: InodeKey(dev: s.dev, ino: s.ino)))
        }
    }

    private func statOf(_ path: String) -> (dev: Int32, ino: UInt64, size: Int64, mtime: Date, cloudOnly: Bool)? {
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        let mtime = Date(timeIntervalSince1970:
            Double(st.st_mtimespec.tv_sec) + Double(st.st_mtimespec.tv_nsec) / 1e9)
        return (st.st_dev, st.st_ino, Int64(st.st_size), mtime, NoCloudDownloads.isCloudOnly(st))
    }

    /// Ordem do keeper (menor = fica). Primeiro critério é a política: com
    /// `.preferVolume` a cópia do volume escolhido ganha de qualquer heurística
    /// de pasta. Depois, o histórico: pasta mais canônica, evita Lixeira e
    /// nomes de cópia, depois mais antigo, depois caminho mais curto.
    private func keeperRank(_ e: FileEntry, _ policy: KeeperPolicy) -> (Int, Int, TimeInterval, Int) {
        let volumePref: Int
        switch policy {
        case .canonicalFolder: volumePref = 0
        case .avoidPaths(let paths): volumePref = paths.contains(e.url.path) ? 1 : 0
        }
        let p = e.url.path
        var rank: Int
        if p.contains("/Documents/") { rank = 0 }
        else if p.contains("/Pictures/") { rank = 1 }
        else if p.contains("/Desktop/") { rank = 3 }
        else if p.contains("/Downloads/") { rank = 4 }
        else { rank = 2 }
        if p.contains("/.Trash/") { rank += 100 }
        let n = e.url.lastPathComponent.lowercased()
        if n.contains(" copy") || n.contains("(1)") || n.contains("cópia") { rank += 10 }
        return (volumePref, rank, e.mtime.timeIntervalSince1970, p.count)
    }

    private func partialHash(_ url: URL, size: Int64) -> String {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return "?" }
        defer { try? fh.close() }
        var hasher = SHA256()
        let head = (try? fh.read(upToCount: partialChunk)) ?? Data()
        hasher.update(data: head)
        if size > Int64(partialChunk) * 2 {
            try? fh.seek(toOffset: UInt64(size - Int64(partialChunk)))
            let tail = (try? fh.read(upToCount: partialChunk)) ?? Data()
            hasher.update(data: tail)
        }
        return hex(hasher.finalize())
    }

    private func fullHash(_ url: URL) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        return hashStream { try autoreleasepool { try fh.read(upToCount: streamChunk) } }
    }

    /// A mesma comparação que o clone usa antes de trocar a cópia.
    private func bytesEqual(_ a: URL, _ b: URL) -> Bool { APFSClone.bytesEqual(a, b) }

    /// Hash de um fluxo lido pedaço a pedaço (`nil` do leitor = fim). Erro de
    /// leitura não tem hash: antes virava "fim do arquivo", e um arquivo só na
    /// nuvem com o iCloud fora do ar (abre, mas a leitura falha) tinha o hash do
    /// pedaço lido até ali.
    func hashStream(_ next: () throws -> Data?) -> String? {
        var hasher = SHA256()
        while true {
            let chunk: Data
            do { chunk = try next() ?? Data() } catch { return nil }
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hex(hasher.finalize())
    }



    private func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
