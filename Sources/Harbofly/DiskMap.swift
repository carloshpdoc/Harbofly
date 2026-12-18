import Foundation
import Darwin

// MARK: - Ler sem baixar da nuvem

/// Roda `body` com a política do macOS que não baixa itens que estão só na nuvem
/// (iCloud com "Otimizar armazenamento", Mesa e Documentos no iCloud): ler um
/// deles falha na hora (EDEADLK) em vez de baixar. Conferido em 2026-12-17: um
/// arquivo só na nuvem continuou só na nuvem, e o iCloud Drive inteiro (137
/// pastas e 54,6 mil arquivos só na nuvem) foi listado em 1,2 s sem baixar nada.
/// A política é da thread, e a thread do GCD é reaproveitada: volta no fim.
enum NoCloudDownloads {
    static func run<T>(_ body: () throws -> T) rethrows -> T {
        let type = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES
        let previous = getiopolicy_np(type, IOPOL_SCOPE_THREAD)
        setiopolicy_np(type, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
        defer { if previous >= 0 { setiopolicy_np(type, IOPOL_SCOPE_THREAD, previous) } }
        return try body()
    }

    /// Arquivo que está só na nuvem: não ocupa o disco, e ler baixa.
    static func isCloudOnly(_ st: stat) -> Bool { st.st_flags & UInt32(SF_DATALESS) != 0 }
}

// MARK: - Mapa do espaço (1.19)

/// Por que uma pasta ficou de fora do mapa. Toda pasta que o mapa não abre
/// aparece numa lista com o motivo: nunca some calada do total.
enum MapSkip: String, Sendable, Codable {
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
struct MapNode: Identifiable, Sendable, Codable {
    enum Status: Sendable, Equatable, Codable { case measured, pending, skipped(MapSkip) }
    /// `systemVolume`, `swapVolume`, `otherVolumes` e `unmeasured` só existem no
    /// mapa do disco inteiro: o tamanho vem do volume (`statfs`), não de pasta
    /// percorrida, e o caminho é um nome (`@system`…), não um lugar no Finder.
    enum Kind: Sendable, Codable { case folder, file, systemTemp, sharedTemp,
                          systemVolume, swapVolume, otherVolumes, unmeasured }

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

    var isDirectory: Bool {
        switch kind {
        case .folder, .systemTemp, .sharedTemp: return true
        default: return false
        }
    }
    /// Fatia que vem do tamanho de um volume: não abre, não aparece no Finder.
    var isVolumeSlice: Bool {
        switch kind {
        case .systemVolume, .swapVolume, .otherVolumes, .unmeasured: return true
        default: return false
        }
    }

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
        // Arquivo grande e fatia de volume também são achados: sem isso o detalhe
        // mostrava a pasta do centro ao passar o mouse num arquivo.
        if let hit = children.first(where: { $0.path == target }) { return hit }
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
struct MapTally: Sendable, Equatable, Codable {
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
    /// Subconjunto de `files`: arquivo que divide blocos com clones do APFS.
    var cloneFiles = 0
    /// Espaço desses arquivos que não entrou no total porque é dividido com
    /// outras cópias (cada uma conta só a parte dela).
    var cloneSharedBytes: Int64 = 0
    /// Medição interrompida (cancelada ou abandonada por travar).
    var interrupted = false

    /// Cada item caiu em exatamente um balde.
    var countCloses: Bool { dirs + files + symlinks + special + unreadable + errors == enumerated }
    var coverageOK: Bool { !interrupted && countCloses }

    mutating func add(_ o: MapTally) {
        enumerated += o.enumerated; dirs += o.dirs; files += o.files; symlinks += o.symlinks
        special += o.special; unreadable += o.unreadable; errors += o.errors
        hardLinkRepeats += o.hardLinkRepeats
        cloneFiles += o.cloneFiles; cloneSharedBytes += o.cloneSharedBytes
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

    /// Parte do espaço do arquivo que é dele: o que é só dele mais o que divide
    /// com clones do APFS repartido entre as cópias. Pelos blocos (`st_blocks`)
    /// cada clone conta o arquivo inteiro: aqui, 39 cópias do Chrome em
    /// /var/folders davam 63,5 GB, e no máximo 7 GB eram reais (2026-12-17).
    ///
    /// O APFS informa quantos arquivos dividem os blocos (`CLONE_REFCNT`, conta o
    /// próprio). Cópia que foi alterada sai da família e diz 1, mesmo dividindo
    /// o resto com as outras: por isso nunca divide por menos de 2. Volume que
    /// não informa fica com os blocos, como antes.
    ///
    /// Calcular a parte privada custa: pedir para todo arquivo dobrava o tempo
    /// do mapa (~/Development: 21,4 s contra 9,9 s). Só pede para quem tem a marca
    /// do inode de que pode dividir blocos (`EF_MAY_SHARE_BLOCKS`): mesmo
    /// resultado (7.929 arquivos, 2,28 GB em 518 mil) em 10,8 s.
    static func fairShare(_ path: UnsafePointer<CChar>, allocated: Int64) -> Int64 {
        guard allocated > 0, mayShareBlocks(path) else { return allocated }
        let want = attrgroup_t(ATTR_CMNEXT_PRIVATESIZE) | attrgroup_t(ATTR_CMNEXT_CLONE_REFCNT)
        var al = attrlist()
        al.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        al.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
        al.forkattr = want
        return withUnsafeTemporaryAllocation(byteCount: 64, alignment: 8) { buf -> Int64 in
            guard let base = buf.baseAddress,
                  getattrlist(path, &al, base, buf.count, UInt32(FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW)) == 0
            else { return allocated }
            let raw = UnsafeRawBufferPointer(buf)
            // Tamanho (4) + atributos devolvidos (20) + PRIVATESIZE (8) + CLONE_REFCNT (4).
            let returned = raw.loadUnaligned(fromByteOffset: 4, as: attribute_set_t.self)
            guard returned.forkattr & want == want else { return allocated }
            let off = 4 + MemoryLayout<attribute_set_t>.size
            return share(allocated: allocated,
                         private: Int64(raw.loadUnaligned(fromByteOffset: off, as: off_t.self)),
                         refcount: raw.loadUnaligned(fromByteOffset: off + 8, as: UInt32.self))
        }
    }

    /// A conta da parte do arquivo, separada da leitura para dar para testar.
    /// Contador 0: o arquivo não tem blocos de dados próprios (comprimido pelo
    /// macOS, o conteúdo fica num anexo) e o APFS não sabe dizer o que ele divide;
    /// conta os blocos. Comparando arquivo a arquivo, 486 dos 487 que davam
    /// metade sem ser clone em ~/Library/Developer eram comprimidos (2026-12-17).
    static func share(allocated: Int64, private own: Int64, refcount: UInt32) -> Int64 {
        guard allocated > 0, refcount > 0 else { return allocated }
        let own = min(max(0, own), allocated)
        return own + (allocated - own) / max(2, Int64(refcount))
    }

    /// Marca do inode: o arquivo pode dividir blocos com outro (clone). Leitura
    /// barata, sem percorrer os blocos. Sem a marca (ou sem resposta), não divide.
    private static func mayShareBlocks(_ path: UnsafePointer<CChar>) -> Bool {
        let want = attrgroup_t(ATTR_CMNEXT_EXT_FLAGS)
        var al = attrlist()
        al.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        al.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
        al.forkattr = want
        return withUnsafeTemporaryAllocation(byteCount: 64, alignment: 8) { buf -> Bool in
            guard let base = buf.baseAddress,
                  getattrlist(path, &al, base, buf.count, UInt32(FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW)) == 0
            else { return false }
            let raw = UnsafeRawBufferPointer(buf)
            guard raw.loadUnaligned(fromByteOffset: 4, as: attribute_set_t.self).forkattr & want == want else { return false }
            let flags = raw.loadUnaligned(fromByteOffset: 4 + MemoryLayout<attribute_set_t>.size, as: UInt64.self)
            return flags & UInt64(EF_MAY_SHARE_BLOCKS) != 0
        }
    }

    /// `fairShare` para um caminho em `String`.
    static func fairShare(path: String, allocated: Int64) -> Int64 {
        path.withCString { fairShare($0, allocated: allocated) }
    }

    /// Mede `path` inteira sem seguir links nem cruzar para outro volume, e sem
    /// baixar o que está só na nuvem (não ocupa o disco, então nada se perde).
    static func measure(path: String, name: String? = nil, kind: MapNode.Kind = .folder,
                        floor: Int64 = defaultFloor, progress: MapProgress) -> (MapNode, MapTally) {
        NoCloudDownloads.run {
            measureLocal(path: path, name: name, kind: kind, floor: floor, progress: progress)
        }
    }

    private static func measureLocal(path: String, name: String?, kind: MapNode.Kind,
                                     floor: Int64, progress: MapProgress) -> (MapNode, MapTally) {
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
                if info == FTS_F && size > 0 {
                    let share = fairShare(e.fts_accpath, allocated: size)
                    if share < size {
                        tally.cloneFiles += 1
                        tally.cloneSharedBytes += size - share
                        size = share
                    }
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

// MARK: - Plano da medição

/// O tamanho dos volumes do disco de inicialização, lido do sistema (`statfs`).
/// No disco inteiro, o mapa percorre só o volume de dados; o resto entra por aqui.
struct DiskVolumes: Sendable, Equatable, Codable {
    var name: String
    /// Volume do macOS, selado e só de leitura: nada ali se apaga.
    var system: Int64
    /// Volume de dados, o que o mapa percorre (apps, contas, /private, /opt…).
    var data: Int64
    /// Memória virtual (/System/Volumes/VM).
    var swap: Int64
    /// O que todos os volumes do contêiner APFS usam juntos (centro da pizza).
    var containerUsed: Int64
    var containerTotal: Int64

    /// Preboot, Recovery, Update…: o que sobra do contêiner.
    var otherVolumes: Int64 { max(0, containerUsed - system - data - swap) }

    static let dataRoot = "/System/Volumes/Data"
    static let swapMount = "/System/Volumes/VM"

    /// Lido agora. Nil fora do arranjo do macOS 10.15+ (volume de sistema +
    /// volume de dados no mesmo contêiner): aí não há o que separar.
    static func current(systemRoot: String = "/", dataRoot: String = dataRoot) -> DiskVolumes? {
        func fs(_ path: String) -> statfs? {
            var s = statfs()
            return statfs(path, &s) == 0 ? s : nil
        }
        guard let sys = fs(systemRoot), let data = fs(dataRoot),
              let systemUsed = spaceUsed(systemRoot), let dataUsed = spaceUsed(dataRoot) else { return nil }
        let bs = Int64(sys.f_bsize)
        // Volumes do mesmo contêiner APFS veem o mesmo tamanho total. O livre não
        // serve para comparar: muda entre uma leitura e outra com o disco em uso
        // (uma medição do disco inteiro saiu sem as fatias do sistema por isso).
        guard sys.f_blocks == data.f_blocks else { return nil }
        var swap: Int64 = 0
        if let vm = fs(swapMount), vm.f_blocks == sys.f_blocks { swap = spaceUsed(swapMount) ?? 0 }
        let name = (try? URL(fileURLWithPath: systemRoot).resourceValues(forKeys: [.volumeLocalizedNameKey]))?
            .volumeLocalizedName ?? "Macintosh HD"
        return DiskVolumes(name: name, system: systemUsed, data: dataUsed, swap: swap,
                           containerUsed: Int64(sys.f_blocks - sys.f_bavail) * bs,
                           containerTotal: Int64(sys.f_blocks) * bs)
    }

    /// O que um volume do APFS usa. No `statfs` o livre é o do contêiner inteiro,
    /// então "total menos livre" dava o uso do contêiner para cada volume (475 GB
    /// para o sistema, que tem 13,8). O `df` lê este atributo; conferido igual.
    static func spaceUsed(_ mount: String) -> Int64? {
        var al = attrlist()
        al.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        al.volattr = attrgroup_t(ATTR_VOL_INFO) | attrgroup_t(ATTR_VOL_SPACEUSED)
        return withUnsafeTemporaryAllocation(byteCount: 32, alignment: 8) { buf -> Int64? in
            guard let base = buf.baseAddress, getattrlist(mount, &al, base, buf.count, 0) == 0 else { return nil }
            // Tamanho (4) + ATTR_VOL_SPACEUSED (8).
            let used = Int64(UnsafeRawBufferPointer(buf).loadUnaligned(fromByteOffset: 4, as: off_t.self))
            return used > 0 ? used : nil
        }
    }
}

/// O que medir, dividido em partes independentes: cada pasta da home e cada
/// pasta da Library vira um trabalho próprio (no disco inteiro, também cada
/// pasta do volume de dados e cada conta). Assim uma parte que trava (provedor
/// de nuvem morto) perde só ela, e o mapa vai aparecendo por partes.
struct DiskMapPlan: Sendable {
    enum Scope: String, Sendable { case home, disk }
    /// Onde o resultado de um trabalho entra na árvore.
    enum Parent: Sendable { case home, library, users, disk }

    struct Job: Sendable {
        let path: String
        let name: String
        let kind: MapNode.Kind
        let parent: Parent
    }

    let home: String
    var scope = Scope.home
    var jobs: [Job] = []
    /// Pastas que o plano decidiu não abrir.
    var skipped: [(node: MapNode, parent: Parent)] = []
    /// Arquivos soltos em cada nível, já medidos.
    var homeFiles = MapNode(name: "", path: "", kind: .folder)
    var libraryFiles = MapNode(name: "", path: "", kind: .folder)
    var usersFiles = MapNode(name: "", path: "", kind: .folder)
    var diskFiles = MapNode(name: "", path: "", kind: .folder)
    var hasLibrary = false
    var hasUsers = false
    /// A home fica dentro de /Users (senão entra direto no disco).
    var homeInUsers = false
    var volumes: DiskVolumes?
    var tally = MapTally()

    static let cloudFolders: Set<String> = ["CloudStorage", "Mobile Documents"]
    static let otherAppsFolders: Set<String> = ["Containers", "Group Containers"]
    /// Pastas da home que o macOS protege: na primeira leitura de cada app ele
    /// mostra um pedido de permissão, e a leitura fica parada até a resposta.
    /// Com 15 s o mapa desistia antes de a pessoa responder (o Documents "parou
    /// de responder" no terminal e no bundle de teste novos, 2026-12-17).
    static let protectedFolders: Set<String> = ["Desktop", "Documents", "Downloads"]
    static let protectedStallLimit: TimeInterval = 120

    /// Quanto esperar sem progresso antes de abandonar um trabalho.
    func stallLimit(for job: Job) -> TimeInterval {
        job.parent == .home && Self.protectedFolders.contains(job.name)
            ? Self.protectedStallLimit : DiskMapRunner.stallLimit
    }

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
                        plan.skip(subPath, name: sub, reason: .cloud, parent: .library)
                    } else if otherAppsFolders.contains(sub) && !fullDiskAccess {
                        plan.skip(subPath, name: sub, reason: .otherApps, parent: .library)
                    } else {
                        plan.jobs.append(Job(path: subPath, name: sub, kind: .folder, parent: .library))
                    }
                }
                continue
            }
            plan.jobs.append(Job(path: path, name: name, kind: .folder, parent: .home))
        }
        for (path, kind) in [(systemTemp, MapNode.Kind.systemTemp), (sharedTemp, .sharedTemp)] {
            guard let path, FileManager.default.fileExists(atPath: path) else { continue }
            plan.jobs.append(Job(path: path, name: (path as NSString).lastPathComponent,
                                 kind: kind, parent: .home))
        }
        return plan
    }

    /// O disco inteiro. Não dá para percorrer `/`: no macOS o volume do sistema e
    /// o de dados têm o mesmo `st_dev`, e /Users é a mesma pasta (mesmo inode) que
    /// /System/Volumes/Data/Users (firmlink), então tudo seria contado duas vezes
    /// (medido em 2026-12-17). O plano percorre o volume de dados pasta por pasta,
    /// a home com as regras de sempre (nuvem e dados de outros apps), e o resto
    /// (sistema, memória virtual, outros volumes) vem do tamanho de cada volume.
    /// `/private` já inclui /var/folders e /tmp: os temporários não entram à parte.
    static func makeDisk(home: String, fullDiskAccess: Bool, volumes: DiskVolumes?,
                         dataRoot: String = DiskVolumes.dataRoot, systemRoot: String = "/") -> DiskMapPlan {
        var plan = make(home: home, fullDiskAccess: fullDiskAccess, systemTemp: nil)
        plan.scope = .disk
        plan.volumes = volumes
        plan.diskFiles = MapNode(name: volumes?.name ?? (systemRoot as NSString).lastPathComponent,
                                 path: systemRoot, kind: .folder)
        let realHome = TempFiles.canonical(home) ?? home
        for (name, isDir) in entries(of: dataRoot) {
            let path = visiblePath(name, dataRoot: dataRoot, systemRoot: systemRoot)
            if !isDir {
                plan.addLoose(path, into: \.diskFiles)
                continue
            }
            guard name == "Users" else {
                plan.jobs.append(Job(path: path, name: name, kind: .folder, parent: .disk))
                continue
            }
            plan.hasUsers = true
            plan.tally.enumerated += 1
            plan.tally.dirs += 1
            plan.usersFiles = MapNode(name: name, path: path, kind: .folder)
            let realUsers = (dataRoot as NSString).appendingPathComponent(name)
            for (user, userIsDir) in entries(of: realUsers) {
                let userPath = (path as NSString).appendingPathComponent(user)
                let real = (realUsers as NSString).appendingPathComponent(user)
                if !userIsDir {
                    plan.addLoose(userPath, into: \.usersFiles)
                } else if TempFiles.canonical(real) == realHome || userPath == home {
                    // A home tem plano próprio; aqui só conta a pasta dela.
                    plan.homeInUsers = true
                    plan.tally.enumerated += 1
                    plan.tally.dirs += 1
                } else {
                    plan.jobs.append(Job(path: userPath, name: user, kind: .folder, parent: .users))
                }
            }
        }
        return plan
    }

    /// O caminho que a pessoa conhece: /Applications em vez de
    /// /System/Volumes/Data/Applications quando os dois são a mesma pasta
    /// (firmlink). Pasta só do volume de dados fica com o caminho dele.
    static func visiblePath(_ name: String, dataRoot: String, systemRoot: String) -> String {
        let visible = (systemRoot as NSString).appendingPathComponent(name)
        let real = (dataRoot as NSString).appendingPathComponent(name)
        var a = stat(), b = stat()
        guard lstat(visible, &a) == 0, lstat(real, &b) == 0,
              a.st_dev == b.st_dev, a.st_ino == b.st_ino else { return real }
        return visible
    }

    private mutating func skip(_ path: String, name: String, reason: MapSkip, parent: Parent) {
        skipped.append((MapNode(name: name, path: path, kind: .folder, status: .skipped(reason)), parent))
        tally.enumerated += 1
        tally.dirs += 1
    }

    /// Arquivo (ou link) solto direto num dos níveis do plano.
    private mutating func addLoose(_ path: String, into key: WritableKeyPath<DiskMapPlan, MapNode>) {
        tally.enumerated += 1
        var st = stat()
        guard lstat(path, &st) == 0 else { tally.errors += 1; return }
        let mode = st.st_mode & S_IFMT
        if mode == S_IFLNK { tally.symlinks += 1 } else if mode == S_IFREG { tally.files += 1 } else { tally.special += 1 }
        var size = Int64(st.st_blocks) * 512
        if mode == S_IFREG && size > 0 {
            let share = DiskMapBuilder.fairShare(path: path, allocated: size)
            if share < size {
                tally.cloneFiles += 1
                tally.cloneSharedBytes += size - share
                size = share
            }
        }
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

    /// Caminhos das fatias que vêm do tamanho de um volume (não são pastas).
    static let systemSlicePath = "@system"
    static let swapSlicePath = "@swap"
    static let otherVolumesSlicePath = "@volumes"
    static let unmeasuredSlicePath = "@unmeasured"

    /// Junta o que já foi medido (`done`, por índice de trabalho) numa árvore.
    /// Trabalho ainda sem resultado entra como fatia "medindo…" de tamanho zero.
    /// `finished`: no disco inteiro, só no fim entra a fatia do que o volume de
    /// dados usa e o mapa não conseguiu ler (no meio da medição ela seria quase
    /// o disco todo).
    func assemble(_ done: [Int: MapNode], finished: Bool = false) -> MapNode {
        var library = libraryFiles
        var home = homeFiles
        var users = usersFiles
        var disk = diskFiles
        func attach(_ node: MapNode, to parent: Parent) {
            switch parent {
            case .home: home.absorb(node)
            case .library: library.absorb(node)
            case .users: users.absorb(node)
            case .disk: disk.absorb(node)
            }
        }
        for (i, job) in jobs.enumerated() {
            attach(done[i] ?? MapNode(name: job.name, path: job.path, kind: job.kind, status: .pending), to: job.parent)
        }
        for s in skipped { attach(s.node, to: s.parent) }
        if hasLibrary {
            library.children.sort { $0.bytes > $1.bytes }
            home.absorb(library)
        }
        home.children.sort { $0.bytes > $1.bytes }
        guard scope == .disk else { return home }

        if homeInUsers { users.absorb(home) } else { disk.absorb(home) }
        if hasUsers {
            users.children.sort { $0.bytes > $1.bytes }
            disk.absorb(users)
        }
        if let v = volumes {
            let measuredData = disk.bytes
            var slices: [(String, String, MapNode.Kind, Int64)] = [
                ("macOS", Self.systemSlicePath, .systemVolume, v.system),
                ("Virtual memory", Self.swapSlicePath, .swapVolume, v.swap),
                ("Other system volumes", Self.otherVolumesSlicePath, .otherVolumes, v.otherVolumes),
            ]
            if finished {
                slices.append(("Not readable", Self.unmeasuredSlicePath, .unmeasured, max(0, v.data - measuredData)))
            }
            for (name, path, kind, bytes) in slices where bytes > 0 {
                disk.absorb(MapNode(name: name, path: path, kind: kind, bytes: bytes))
            }
        }
        disk.children.sort { $0.bytes > $1.bytes }
        return disk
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
                                            floor: DiskMapBuilder.defaultFloor, progress: progress,
                                            stallLimit: plan.stallLimit(for: job))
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

    // O que a tela mostra: sempre o escopo escolhido.
    @Published private(set) var root: MapNode?
    /// O escopo na tela está sendo medido (o outro pode estar medindo em segundo plano).
    @Published private(set) var measuring = false
    /// Itens percorridos até agora na medição do escopo na tela.
    @Published private(set) var entries = 0
    /// Quando o mapa na tela foi medido (nil enquanto não há medição completa).
    @Published private(set) var measuredAt: Date?
    @Published private(set) var tally = MapTally()
    /// Pastas sendo medidas de novo com mais detalhe.
    @Published private(set) var refining: Set<String> = []
    /// Muda a cada troca da árvore: chave barata para recalcular o desenho.
    @Published private(set) var revision = 0
    /// Sua pasta (home) ou o disco inteiro. Lembrado entre aberturas do app.
    @Published private(set) var scope: DiskMapPlan.Scope
    /// Tamanho dos volumes no disco inteiro (nil na home).
    @Published private(set) var volumes: DiskVolumes?
    /// Lendo do disco a última medição (só na primeira vez que a aba abre).
    @Published private(set) var opening = false

    /// Uma medição em andamento. Cada escopo tem a sua, e trocar de escopo ou de
    /// aba não cancela: antes, trocar no meio cancelava o disco inteiro e voltar
    /// começava do zero (visto pelo Carlos em 2026-12-17).
    private struct Run {
        let gen: Int
        let progress: MapProgress
        let started: Date
        let trigger: String
        var plan: DiskMapPlan?
        var done: [Int: MapNode] = [:]
        var jobsTally = MapTally()
    }
    private var runs: [DiskMapPlan.Scope: Run] = [:]
    /// Última medição completa de cada escopo (também salva em disco).
    private var results: [DiskMapPlan.Scope: MapSnapshot] = [:]
    /// Árvore parcial da primeira medição de um escopo (sem resultado anterior).
    private var partial: [DiskMapPlan.Scope: MapNode] = [:]
    private var generation = 0
    private var ticker: Timer?
    private var loaded = false

    /// Medição salva mais velha que isso é refeita sozinha ao abrir o mapa, com a
    /// antiga na tela até a nova terminar.
    static let autoRefreshAge: TimeInterval = 86_400
    static let scopeKey = "mapScope"

    init() {
        scope = DiskMapPlan.Scope(rawValue: UserDefaults.standard.string(forKey: Self.scopeKey) ?? "") ?? .home
    }

    /// Sem Acesso Total ao Disco o macOS esconde ~/Library/Safari (mesmo teste
    /// do analytics): é o sinal de que dá para abrir Containers sem pedido.
    nonisolated static var fullDiskAccess: Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: NSHomeDirectory() + "/Library/Safari")) != nil
    }

    /// Caminho real de uma pasta pedida no CLI. `resolvingSymlinksInPath` tira o
    /// /private da frente e devolve /tmp ou /var, que são links: o mapa media o
    /// link e dava "Zero KB" com a conta fechada (visto em 2026-12-17).
    nonisolated static func resolve(_ path: String) -> String? {
        TempFiles.canonical((path as NSString).expandingTildeInPath)
    }

    /// Temporários do usuário (/private/var/folders/…/T), fora da home.
    nonisolated static var systemTemp: String {
        URL(fileURLWithPath: NSTemporaryDirectory()).resolvingSymlinksInPath().path
    }
    /// /tmp, compartilhado entre usuários (o que é de outro fica ilegível e conta).
    nonisolated static let sharedTemp = "/private/tmp"

    /// A aba do mapa abriu: mostra o que já foi medido (lido do disco na primeira
    /// vez) e só mede se não houver nada, ou se a medição salva tiver mais de um dia.
    func appear() {
        guard loaded else {
            loaded = true
            opening = true
            DispatchQueue.global(qos: .userInitiated).async {
                let stored = MapStore.loadAll()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        // Medição que terminou enquanto lia o disco é mais nova: fica.
                        for (s, snap) in stored where self.results[s] == nil { self.results[s] = snap }
                        self.opening = false
                        self.publish()
                        self.measureIfNeeded()
                    }
                }
            }
            return
        }
        publish()
        measureIfNeeded()
    }

    private func measureIfNeeded() {
        guard runs[scope] == nil else { return }
        if let r = results[scope] {
            if Date().timeIntervalSince(r.at) > Self.autoRefreshAge { start(scope, trigger: "auto") }
        } else if partial[scope] == nil {
            start(scope, trigger: "first")
        }
    }

    /// "Medir de novo": o mapa atual fica na tela até o novo terminar.
    func measure() {
        guard runs[scope] == nil else { return }
        start(scope, trigger: results[scope] == nil ? "first" : "manual")
    }

    /// Troca entre a home e o disco inteiro. A medição em andamento continua em
    /// segundo plano; a do outro escopo aparece na hora, ou começa se não houver.
    func setScope(_ new: DiskMapPlan.Scope) {
        guard new != scope else { return }
        scope = new
        UserDefaults.standard.set(new.rawValue, forKey: Self.scopeKey)
        publish()
        if loaded { measureIfNeeded() }
    }

    /// "Parar": só a medição do escopo na tela. O que já foi medido fica na tela.
    func cancel() {
        guard let run = runs[scope] else { return }
        run.progress.cancel()
        runs[scope] = nil
        stopTickerIfIdle()
        publish()
    }

    private func start(_ s: DiskMapPlan.Scope, trigger: String) {
        generation += 1
        let gen = generation
        let progress = MapProgress()
        runs[s] = Run(gen: gen, progress: progress, started: Date(), trigger: trigger)
        let home = NSHomeDirectory()
        let fda = Self.fullDiskAccess
        let temp = Self.systemTemp
        let shared = Self.sharedTemp
        startTicker()
        publish()
        // O dono é único (`shared`) e vive o app inteiro: capturar forte é seguro.
        DispatchQueue.global(qos: .userInitiated).async {
            let plan = s == .disk
                ? DiskMapPlan.makeDisk(home: home, fullDiskAccess: fda, volumes: DiskVolumes.current())
                : DiskMapPlan.make(home: home, fullDiskAccess: fda, systemTemp: temp, sharedTemp: shared)
            // Fila principal (FIFO): o começo, cada parte e o fim chegam em ordem.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.begin(s, plan, gen: gen) }
            }
            DiskMapRunner.run(plan, progress: progress) { i, node, tally in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.jobFinished(s, i, node, tally, gen: gen) }
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(s, gen: gen) }
            }
        }
    }

    private func begin(_ s: DiskMapPlan.Scope, _ plan: DiskMapPlan, gen: Int) {
        guard runs[s]?.gen == gen else { return }
        runs[s]?.plan = plan
        if results[s] == nil { partial[s] = plan.assemble([:]) }
        if s == scope { publish() }
    }

    private func jobFinished(_ s: DiskMapPlan.Scope, _ i: Int, _ node: MapNode, _ t: MapTally, gen: Int) {
        guard runs[s]?.gen == gen, let plan = runs[s]?.plan else { return }
        runs[s]?.done[i] = node
        runs[s]?.jobsTally.add(t)
        // Com um mapa anterior na tela, a nova medição só aparece no fim.
        guard results[s] == nil, let done = runs[s]?.done else { return }
        partial[s] = plan.assemble(done)
        if s == scope { publish() }
    }

    private func finish(_ s: DiskMapPlan.Scope, gen: Int) {
        guard let run = runs[s], run.gen == gen, let plan = run.plan else { return }
        var total = plan.tally
        total.add(run.jobsTally)
        let tree = plan.assemble(run.done, finished: true)
        let snap = MapSnapshot(root: tree, tally: total, at: Date(), volumes: plan.volumes)
        results[s] = snap
        partial[s] = nil
        runs[s] = nil
        stopTickerIfIdle()
        if s == scope { publish() }
        DispatchQueue.global(qos: .utility).async { MapStore.save(snap, scope: s) }
        Analytics.mapMeasured(MapReport(scope: s, seconds: Date().timeIntervalSince(run.started),
                                        tally: total, root: tree, home: plan.home, trigger: run.trigger))
    }

    /// Copia para as propriedades publicadas o estado do escopo na tela.
    private func publish() {
        let r = results[scope]
        root = r?.root ?? partial[scope]
        measuredAt = r?.at
        tally = r?.tally ?? MapTally()
        volumes = r?.volumes ?? runs[scope]?.plan?.volumes
        measuring = runs[scope] != nil
        entries = runs[scope]?.progress.entries ?? 0
        revision += 1
    }

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let run = self.runs[self.scope] else { return }
                self.entries = run.progress.entries
            }
        }
    }

    private func stopTickerIfIdle() {
        guard runs.isEmpty else { return }
        ticker?.invalidate()
        ticker = nil
    }

    /// Ao entrar numa pasta pequena cujo detalhe ficou abaixo do piso da home,
    /// mede só ela de novo com piso proporcional. Pasta grande já tem detalhe.
    func refine(_ node: MapNode) {
        let floor = Self.refinedFloor(node.bytes)
        let s = scope
        guard runs[s] == nil, let measuredAt = results[s]?.at, node.isDirectory, node.status == .measured,
              node.bytes > 0, node.otherBytes > node.bytes / 10, node.floor > floor,
              !refining.contains(node.path) else { return }
        refining.insert(node.path)
        let (path, name, kind) = (node.path, node.name, node.kind)
        DispatchQueue.global(qos: .userInitiated).async {
            let (fresh, tally) = DiskMapRunner.guarded(path: path, name: name, kind: kind,
                                                       floor: floor, progress: MapProgress())
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.refining.remove(path)
                    // Só no mesmo mapa em que foi pedido (não num medido depois).
                    guard self.results[s]?.at == measuredAt, !tally.interrupted, fresh.status == .measured,
                          var snap = self.results[s], snap.root.replace(path, with: fresh) else { return }
                    self.results[s] = snap
                    if s == self.scope { self.publish() }
                }
            }
        }
    }

    /// Piso para medir de novo uma pasta: ~1/4000 do tamanho dela (uma fatia de
    /// 0,1° já é invisível), nunca abaixo de um bloco.
    nonisolated static func refinedFloor(_ bytes: Int64) -> Int64 { max(4096, bytes / 4000) }
}

/// Uma medição completa, como fica salva em disco.
struct MapSnapshot: Codable, Sendable {
    var root: MapNode
    let tally: MapTally
    let at: Date
    let volumes: DiskVolumes?
}

/// Última medição de cada escopo em ~/Library/Caches/<id do app>: ao abrir o app,
/// o mapa aparece na hora em vez de medir de novo. Só fica no Mac (é a lista das
/// pastas e o tamanho delas, como o próprio mapa mostra).
enum MapStore {
    /// Versão do formato: arquivo de outra versão é ignorado e o mapa mede de novo.
    static let version = 1

    private struct File: Codable {
        let version: Int
        let snapshot: MapSnapshot
    }

    static var defaultDirectory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Caches")
        return caches.appendingPathComponent(Bundle.main.bundleIdentifier ?? "app.harbofly")
    }

    static func url(_ scope: DiskMapPlan.Scope, in dir: URL) -> URL {
        dir.appendingPathComponent("map-\(scope.rawValue).lzfse")
    }

    /// Comprimido (LZFSE): o JSON puro dava 21 MB no disco inteiro e 16 MB na
    /// home, gravados a cada medição (medido em 2026-12-17).
    static func save(_ snap: MapSnapshot, scope: DiskMapPlan.Scope, in dir: URL = defaultDirectory) {
        guard let json = try? JSONEncoder().encode(File(version: version, snapshot: snap)),
              let packed = try? (json as NSData).compressed(using: .lzfse) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? (packed as Data).write(to: url(scope, in: dir), options: .atomic)
    }

    static func load(_ scope: DiskMapPlan.Scope, in dir: URL = defaultDirectory) -> MapSnapshot? {
        guard let packed = try? Data(contentsOf: url(scope, in: dir)),
              let json = try? (packed as NSData).decompressed(using: .lzfse),
              let file = try? JSONDecoder().decode(File.self, from: json as Data), file.version == version
        else { return nil }
        return file.snapshot
    }

    static func loadAll(in dir: URL = defaultDirectory) -> [DiskMapPlan.Scope: MapSnapshot] {
        var out: [DiskMapPlan.Scope: MapSnapshot] = [:]
        for s in [DiskMapPlan.Scope.home, .disk] { out[s] = load(s, in: dir) }
        return out
    }
}
