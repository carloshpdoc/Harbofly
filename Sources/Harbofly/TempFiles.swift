import Foundation

/// Sobras nas pastas temporárias (`/private/tmp` e o `$TMPDIR` do usuário).
///
/// O macOS só limpa essas pastas no reboot ou na limpeza periódica dele, então
/// um build ou uma sessão que ficou para trás ocupa espaço por dias. Medido em
/// 2026-12-12 nesta máquina: 9 itens parados somando 11,5 GB (8,9 GB de um
/// DerivedData fora do lugar padrão). O que ficou de fora, por motivo, nas
/// 24.650 entradas: 23.700 pequenas (<10 MB, 0,03 GB no total), 362 ativas,
/// 360 com socket ou pipe, 218 do sistema; sessões do Claude Code com menos de
/// 1 dia (20 GB) ou com worktree dentro (4,4 GB).
///
/// Regras, todas conservadoras:
/// - Só entra o que está parado há pelo menos `minIdle`: o arquivo mais novo
///   dentro do item (não a data da pasta) tem de ser mais velho que isso.
/// - Nunca entra item com socket ou pipe dentro (um processo está usando) nem
///   com `.git` dentro (worktree ou repo: quem remove é o scanner de worktrees,
///   pelo git, que recusa se houver mudança).
/// - Nunca entra item de outro usuário, de serviço do sistema (`com.apple.*`),
///   link simbólico ou ponto de montagem.
/// - Tier cuidado, com uma exceção: sobra que se refaz sozinha (build do Xcode,
///   saída de testes, cache de runtime) parada há `safeIdle` vira segura e entra
///   no auto-clean e no "limpar tudo seguro". Sessão do Claude Code, log e o que
///   não se reconhece ficam sempre em cuidado.
/// - Na hora de apagar (app e CLI), `refusal` confere de novo: se voltou a ser
///   usado ou tem arquivo aberto, não mexe. E vai sempre para a Lixeira.
/// - Pasta grande mas ativa (ex.: `claude-501`, que tem a sessão aberta agora)
///   não some da lista: desce até `maxDepth` níveis e lista as subpastas paradas.
///   O mesmo vale para o `cursor-sandbox-cache` do Cursor Agent: cada sessão
///   cria uma pasta nova lá dentro e abandona a anterior.
enum TempFiles {
    /// Parado há pelo menos 1 dia.
    static let minIdle: TimeInterval = 86_400
    /// Parado há pelo menos 3 dias: sobra que se refaz sozinha vira segura.
    static let safeIdle: TimeInterval = 3 * 86_400
    /// Níveis abaixo da entrada de topo a examinar quando ela está ativa
    /// (`claude-501/<projeto>/<sessão>` precisa de 2).
    static let maxDepth = 2
    /// Repositório dentro do item: quem remove worktree é o git (que recusa se
    /// houver mudança), e um repo de outro sistema pode ter trabalho não salvo.
    static let vcsMarkers: Set<String> = [".git", ".hg", ".svn", ".jj"]
    static func isVCS(_ name: String) -> Bool { vcsMarkers.contains(name) || name.hasSuffix(".git") }

    /// Repo bare com qualquer nome (`git clone --bare x copia`): `HEAD` + `objects/`
    /// + `refs/`, o mesmo que o git confere para reconhecer um repo.
    static func isBareRepo(_ url: URL) -> Bool {
        var st = stat()
        guard lstat(url.appendingPathComponent("HEAD").path, &st) == 0, st.st_mode & S_IFMT != S_IFDIR else { return false }
        for dir in ["objects", "refs"] {
            guard lstat(url.appendingPathComponent(dir).path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR else { return false }
        }
        return true
    }

    /// Serviços do sistema guardam estado aqui enquanto rodam.
    static let systemPrefix = "com.apple."

    /// Pastas varridas: `/private/tmp` e o `$TMPDIR` (por usuário, em /var/folders).
    /// Caminhos em forma canônica (`realpath`: `/tmp` e `/var` viram
    /// `/private/...`, igual ao que o `lsof` devolve).
    static func roots(tmpdir: String = NSTemporaryDirectory()) -> [URL] {
        var out: [URL] = []
        for raw in ["/private/tmp", tmpdir] {
            guard let real = canonical(raw), !out.contains(where: { $0.path == real }) else { continue }
            out.append(URL(fileURLWithPath: real, isDirectory: true))
        }
        return out
    }

    static func canonical(_ path: String) -> String? {
        guard let r = realpath(path, nil) else { return nil }
        defer { free(r) }
        return String(cString: r)
    }

    /// Por que um item não pode ser oferecido.
    /// `active`: algo lá dentro foi mexido há menos de `minIdle` (o passeio
    /// parou ali, então um socket mais adiante pode não ter sido visto).
    /// Repo (`git`) é o único bloqueio que deixa descer pras irmãs: os outros
    /// prevalecem sobre ele ao subir pra pasta-mãe.
    enum Block: String { case inUse, git, unreadable, otherVolume, active }

    struct Node {
        let url: URL
        var bytes: Int64 = 0
        var newest: Date? = nil
        var block: Block? = nil
        var children: [Node] = []
        /// O passeio parou no 1º arquivo recente: `bytes` é parcial, e o nó
        /// não pode ser oferecido (está ativo de qualquer jeito).
        var stoppedEarly = false
    }

    /// Mede `url` (tamanho, arquivo mais novo, bloqueio) num único passeio. Com
    /// `depth > 0` guarda as subpastas medidas, pra descer se `url` estiver ativa.
    /// `activeAfter`: arquivo mais novo que isso = ativo; o passeio para ali
    /// (as sessões ativas do Claude Code somavam 20 GB que não seriam oferecidos).
    static func measure(_ url: URL, depth: Int, device: dev_t, activeAfter: Date? = nil) -> Node {
        var node = Node(url: url)
        var st = stat()
        guard lstat(url.path, &st) == 0 else { node.block = .unreadable; return node }
        if st.st_dev != device { node.block = .otherVolume; return node }
        let type = st.st_mode & S_IFMT
        if type == S_IFSOCK || type == S_IFIFO { node.block = .inUse; return node }
        if isVCS(url.lastPathComponent) || (type == S_IFDIR && isBareRepo(url)) { node.block = .git }
        // ctime além do mtime: extrair com tar/ditto/unzip ou `cp -p` restaura
        // um mtime antigo, mas o ctime marca a hora da extração e não dá pra forjar.
        let own = Date(timeIntervalSince1970: TimeInterval(max(st.st_mtimespec.tv_sec, st.st_ctimespec.tv_sec)))
        guard type == S_IFDIR else {
            node.bytes = Int64(st.st_blocks) * 512
            node.newest = own
            return node
        }
        if depth > 0 {
            let names: [String]
            do { names = try FileManager.default.contentsOfDirectory(atPath: url.path) }
            catch { node.block = .unreadable; return node }
            var newest = own
            for name in names {
                let child = measure(url.appendingPathComponent(name), depth: depth - 1, device: device,
                                    activeAfter: activeAfter)
                node.bytes += child.bytes
                if let d = child.newest, d > newest { newest = d }
                if let b = child.block ?? (child.stoppedEarly ? .active : nil),
                   node.block == nil || node.block == .git { node.block = b }
                node.children.append(child)
            }
            node.newest = newest
            return node
        }
        walk(url, into: &node, own: own, device: device, activeAfter: activeAfter)
        return node
    }

    /// Passeio completo sem guardar filhos. Para no primeiro bloqueio: o item
    /// não será oferecido, então o tamanho exato deixa de importar.
    private static func walk(_ url: URL, into node: inout Node, own: Date, device: dev_t, activeAfter: Date?) {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
                                      .contentModificationDateKey, .attributeModificationDateKey,
                                      .fileResourceTypeKey]
        var failed = false
        guard let en = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: keys, options: [],
            errorHandler: { _, _ in failed = true; return true }
        ) else { node.block = .unreadable; return }
        var total: Int64 = 0
        var newest = own
        for case let f as URL in en {
            if isVCS(f.lastPathComponent)
                || (f.lastPathComponent == "HEAD" && isBareRepo(f.deletingLastPathComponent())) {
                node.block = .git; return
            }
            guard let v = try? f.resourceValues(forKeys: Set(keys)) else { failed = true; continue }
            if v.fileResourceType == .socket || v.fileResourceType == .namedPipe { node.block = .inUse; return }
            if v.fileResourceType == .directory {
                var st = stat()
                if lstat(f.path, &st) == 0, st.st_dev != device { node.block = .otherVolume; return }
            }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            if let d = v.contentModificationDate, d > newest { newest = d }
            if let d = v.attributeModificationDate, d > newest { newest = d }
            if let cut = activeAfter, newest > cut {
                node.bytes = total; node.newest = newest; node.stoppedEarly = true
                return
            }
        }
        // Subpasta ilegível: não dá pra afirmar que está parada nem que sai inteira.
        if failed { node.block = .unreadable }
        node.bytes = total
        node.newest = newest
    }

    /// Itens a oferecer: o próprio nó se estiver parado, livre e grande o
    /// bastante; senão, as subpastas que estiverem.
    ///
    /// Só desce quando o único bloqueio é um repo (a worktree fica com o
    /// scanner de worktrees; as irmãs dela podem sair). Pasta ativa, com socket,
    /// em outro volume ou ilegível protege o nó INTEIRO: um serviço costuma
    /// guardar o socket ao lado dos dados (Postgres de teste: socket em `app/`,
    /// dados em `app/pgdata/`, parados há dias com o banco vivo).
    /// Exceção: a pasta de sessões do Claude Code, onde cada subpasta é uma
    /// sessão independente e o que está ativo é a sessão dele.
    /// Nunca desce PARA DENTRO de um repo (o próprio nó é o `.git`, ou tem um
    /// filho direto que é): o conteúdo dele, inclusive `.git/objects`, é do repo.
    static func select(_ n: Node, now: Date, minIdle: TimeInterval = minIdle, minBytes: Int64,
                       openPaths: [String] = []) -> [Node] {
        if n.block == nil, !n.stoppedEarly, n.bytes >= minBytes, let d = n.newest, now.timeIntervalSince(d) >= minIdle,
           !isOpen(n.url.path, in: openPaths) {
            return [n]
        }
        guard !isRepo(n), n.block == .git || isSessionContainer(n.url) else { return [] }
        return n.children.flatMap { select($0, now: now, minIdle: minIdle, minBytes: minBytes, openPaths: openPaths) }
    }

    /// O nó é um repositório (worktree, clone ou bare) ou a pasta de VCS dele.
    static func isRepo(_ n: Node) -> Bool {
        isVCS(n.url.lastPathComponent) || isBareRepo(n.url) || n.children.contains { isVCS($0.url.lastPathComponent) }
    }

    /// `claude-<uid>` ou uma pasta de projeto dentro dela (não a sessão em si),
    /// ou o `cursor-sandbox-cache` (cada `<hex>` dentro dele é de uma sessão).
    static func isSessionContainer(_ url: URL) -> Bool {
        let comps = url.pathComponents
        if comps.last == cursorSandboxName { return true }
        guard let i = claudeIndex(comps) else { return false }
        return comps.count - 1 <= i + 1
    }

    // MARK: - Arquivos abertos

    /// Caminhos que processos do usuário têm abertos agora (arquivos, cwd,
    /// executável), via `lsof`. nil = não deu pra medir: quem chama trata como
    /// "em uso" (na dúvida, não apaga). Medido: ~0,5 s, 125 mil linhas.
    static func openPaths() -> [String]? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        p.arguments = ["-n", "-P", "-w", "-u", String(getuid()), "-Fn"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        // Lê até o fim antes de esperar: saída grande enche o pipe e trava.
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        // lsof sai com 1 quando algum processo não pôde ser lido: a lista do
        // resto continua válida. Sem nenhuma linha, não houve medida.
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let paths = text.split(separator: "\n").compactMap { $0.first == "n" ? String($0.dropFirst()) : nil }
        return paths.isEmpty ? nil : paths
    }

    /// Algum caminho aberto é `path` ou está dentro dele.
    static func isOpen(_ path: String, in open: [String]) -> Bool {
        let prefix = path.hasSuffix("/") ? path : path + "/"
        return open.contains { $0 == path || $0.hasPrefix(prefix) }
    }

    /// Entrada de topo que nem chega a ser medida.
    static func skipTopLevel(_ url: URL, uid: uid_t) -> Bool {
        if url.lastPathComponent.hasPrefix(systemPrefix) { return true }
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return true }
        if st.st_uid != uid { return true }
        return (st.st_mode & S_IFMT) == S_IFLNK
    }

    /// Itens parados de todas as raízes.
    static func scan(minBytes: Int64, now: Date = Date()) -> [Node] {
        let uid = getuid()
        // Sem a lista de abertos não há como saber o que está em uso: não oferece nada.
        guard let open = openPaths() else { return [] }
        var out: [Node] = []
        for root in roots() {
            var rst = stat()
            guard lstat(root.path, &rst) == 0,
                  let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { continue }
            for name in names {
                let url = root.appendingPathComponent(name)
                if skipTopLevel(url, uid: uid) { continue }
                let node = measure(url, depth: maxDepth, device: rst.st_dev,
                                   activeAfter: now.addingTimeInterval(-minIdle))
                out += select(node, now: now, minBytes: minBytes, openPaths: open)
            }
        }
        return out
    }

    /// Confere de novo na hora de apagar: entre o scan e o clique, um processo
    /// pode ter voltado a usar a pasta.
    /// `open` = arquivos abertos agora (`openPaths()`); nil = não medido. Só é
    /// avaliado depois do passeio, que leva segundos numa pasta grande: assim a
    /// medida fica colada na hora de apagar, item a item, e não no começo do lote.
    static func stillIdle(_ url: URL, now: Date = Date(), idle: TimeInterval = minIdle,
                          open: @autoclosure () -> [String]?) -> Bool {
        // Volume da pasta-mãe: se o item virou ponto de montagem depois do scan,
        // o st_dev dele difere e o measure bloqueia.
        var st = stat()
        guard lstat(url.deletingLastPathComponent().path, &st) == 0 else { return false }
        let n = measure(url, depth: 0, device: st.st_dev)
        guard n.block == nil, let d = n.newest, now.timeIntervalSince(d) >= idle else { return false }
        guard let open = open(), !isOpen(url.path, in: open) else { return false }
        return true
    }

    /// Por que não apagar um temporário agora (app e CLI usam a mesma regra).
    enum Refusal { case gone, busy }

    /// Rechecagem na hora de apagar. nil = pode ir para a Lixeira.
    /// `gone`: já não existe (benigno). `busy`: voltou a ser usado ou tem
    /// arquivo aberto desde o scan (ou não deu para medir).
    /// Item seguro tem de continuar parado há `safeIdle`, não só `minIdle`: a
    /// lista pode ter dias, e um reuso no meio tira o item da regra.
    static func refusal(_ url: URL, tier: Tier, now: Date = Date(), open: @autoclosure () -> [String]?) -> Refusal? {
        guard FileManager.default.fileExists(atPath: url.path) else { return .gone }
        let idle = tier == .safe ? safeIdle : minIdle
        return stillIdle(url, now: now, idle: idle, open: open()) ? nil : .busy
    }

    /// Tier de uma sobra: segura só se ela se refaz sozinha e está parada há
    /// `safeIdle`. Sem data medida, cuidado.
    static func tier(_ url: URL, kind: Kind, newest: Date?, now: Date = Date()) -> Tier {
        guard regenerable(url, kind: kind), let d = newest, now.timeIntervalSince(d) >= safeIdle else { return .caution }
        return .safe
    }

    /// Nomes que a própria ferramenta cria e refaz sozinha na próxima execução.
    static let safeTestPrefixes = ["maestro_xctestrunner", "pytest-of-"]
    static let safeRuntimePrefixes = ["v8-compile-cache", "playwright-transform-cache"]
    /// Resultado de teste é registro de uma rodada (falhas, vídeo, screenshots):
    /// rodar de novo gera outro, não o mesmo.
    static let testRecordPrefixes = ["ResultBundle_", "XCTest", "xctest"]
    /// O que o Xcode cria na raiz de uma pasta de DerivedData. Medido em
    /// 2026-12-15 (um `-derivedDataPath` no /tmp e 5 pastas de projeto do
    /// DerivedData padrão). Qualquer outra coisa na raiz = não é só build.
    static let derivedDataRootNames: Set<String> = [
        "info.plist", "Build", "Logs", "Index.noindex", "SourcePackages", "CompilationCache.noindex",
        "ModuleCache.noindex", "SDKExplicitPrecompiledModules", "SDKStatCaches.noindex", "TestResults",
        ".DS_Store",
    ]

    /// Só pasta, só de ferramenta conhecida. Fica em cuidado: resultado de
    /// teste, prefixo genérico que pode casar com arquivo do usuário (`uv-`,
    /// `tsx-`, `yarn--`, `.bun-`), sessão do Claude Code, log e o desconhecido.
    static func regenerable(_ url: URL, kind: Kind) -> Bool {
        var st = stat()
        guard lstat(url.path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR else { return false }
        let name = url.lastPathComponent
        switch kind {
        case .xcodeBuild:
            if name == "swift-generated-sources" || xcodePrefixes.contains(where: name.hasPrefix) { return true }
            // `-derivedDataPath` apontado para uma pasta com código junto: só a
            // pasta que tem apenas o que o Xcode cria é segura.
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return false }
            return names.allSatisfy(derivedDataRootNames.contains)
        case .testOutput:
            // Pasta de UUID com `.xctestrun` dentro fica em cuidado: o nome não diz de quem é.
            if name.hasSuffix(".xcresult") || testRecordPrefixes.contains(where: name.hasPrefix) { return false }
            return safeTestPrefixes.contains(where: name.hasPrefix)
        case .runtimeCache:
            return runtimeCacheNames.contains(name) || safeRuntimePrefixes.contains(where: name.hasPrefix)
        case .cursorCache:
            return isKnownCursorCache(url)
        case .claudeSession, .log, .other:
            return false
        }
    }

    // MARK: - Cursor Agent

    /// Cache que o Cursor Agent cria para os comandos do sandbox:
    /// `<tmpdir>/cursor-sandbox-cache/<hex>/<ferramenta>`. O `<hex>` é sorteado
    /// por processo (lido no código do cursor-agent 2026.12.10), então cada
    /// sessão nova começa outra pasta e abandona a anterior. Num Mac chegou a 45 GB.
    static let cursorSandboxName = "cursor-sandbox-cache"
    /// O que o Cursor Agent cria dentro de cada `<hex>`: uma pasta por variável de
    /// ambiente que ele aponta para lá (NPM_CONFIG_CACHE → npm, CARGO_TARGET_DIR →
    /// cargo-target, GOCACHE → go-build…). Tudo cache ou build que a ferramenta refaz.
    static let cursorCacheNames: Set<String> = [
        "npm", "pnpm-store", "go-build", "go-mod", "cargo-target", "pip", "uv", "bun", "yarn", "node-gyp",
        "playwright", "puppeteer", "turbo", "gradle", "conda", "poetry", "gem-specs", "composer", "homebrew",
        "cypress", "nx", "nuget", "ccache", "cocoapods", ".DS_Store",
    ]

    static func cursorIndex(_ comps: [String]) -> Int? { comps.firstIndex(of: cursorSandboxName) }

    /// Pasta de sessão (`<hex>`): só hexadecimal, como o Cursor Agent sorteia.
    static func isCursorSessionName(_ name: String) -> Bool {
        name.count >= 8 && name.allSatisfy(\.isHexDigit)
    }

    /// Só o que o Cursor Agent cria: a pasta inteira, uma sessão `<hex>` ou uma
    /// pasta de ferramenta dentro dela, sem nada de nome desconhecido no meio
    /// (versão mais antiga do Cursor com outras pastas fica em cuidado).
    static func isKnownCursorCache(_ url: URL) -> Bool {
        let comps = url.pathComponents
        guard let i = cursorIndex(comps) else { return false }
        let fm = FileManager.default
        func isDir(_ u: URL) -> Bool {
            var st = stat()
            return lstat(u.path, &st) == 0 && st.st_mode & S_IFMT == S_IFDIR
        }
        func sessionIsKnown(_ u: URL) -> Bool {
            guard isDir(u), isCursorSessionName(u.lastPathComponent),
                  let names = try? fm.contentsOfDirectory(atPath: u.path) else { return false }
            return names.allSatisfy(cursorCacheNames.contains)
        }
        switch comps.count - 1 - i {
        case 0:
            guard let names = try? fm.contentsOfDirectory(atPath: url.path) else { return false }
            return names.allSatisfy { $0 == ".DS_Store" || sessionIsKnown(url.appendingPathComponent($0)) }
        case 1:
            return sessionIsKnown(url)
        case 2:
            return isCursorSessionName(comps[i + 1]) && cursorCacheNames.contains(url.lastPathComponent)
        default:
            return false
        }
    }

    // MARK: - O que é

    enum Kind: String, CaseIterable {
        case claudeSession, cursorCache, xcodeBuild, testOutput, runtimeCache, log, other

        /// Categoria genérica pra histórico e telemetria (nunca o nome da pasta).
        var category: String {
            switch self {
            case .claudeSession: return "TempClaude"
            case .cursorCache: return "TempCursor"
            case .xcodeBuild: return "TempXcode"
            case .testOutput: return "TempTests"
            case .runtimeCache: return "TempRuntime"
            case .log: return "TempLog"
            case .other: return "TempOther"
            }
        }

        var detailKey: KeyPath<L, String> {
            switch self {
            case .claudeSession: return \.tempClaude
            case .cursorCache: return \.tempCursor
            case .xcodeBuild: return \.tempXcode
            case .testOutput: return \.tempTests
            case .runtimeCache: return \.tempRuntime
            case .log: return \.tempLog
            case .other: return \.tempOther
            }
        }
    }

    static let runtimeCacheNames: Set<String> = ["node-compile-cache", "jiti", "node-jiti"]
    static let runtimeCachePrefixes = ["v8-compile-cache", "playwright-transform-cache", ".bun-", "tsx-",
                                       "yarn--", "uv-"]
    static let testPrefixes = ["maestro_", "pytest-of-", "XCTest", "xctest", "ResultBundle_"]
    static let testSuffixes = [".xcresult", ".xctestrun"]
    static let logSuffixes = [".log", ".xcdistributionlogs"]
    /// Pastas temporárias do driver do compilador Swift.
    static let xcodePrefixes = ["TemporaryDirectory."]

    /// Pasta `claude-<uid>` do Claude Code, se `url` estiver dentro dela. Só a do
    /// usuário atual: `claude-<outro número>` pode ser de qualquer programa, e a
    /// regra de sessões independentes oferece pasta ao lado de um socket.
    static func claudeIndex(_ comps: [String], uid: uid_t = getuid()) -> Int? {
        comps.firstIndex(of: "claude-\(uid)")
    }

    static func kind(of url: URL) -> Kind {
        if claudeIndex(url.pathComponents) != nil { return .claudeSession }
        if cursorIndex(url.pathComponents) != nil { return .cursorCache }
        let name = url.lastPathComponent
        if logSuffixes.contains(where: name.hasSuffix) { return .log }
        if testPrefixes.contains(where: name.hasPrefix) || testSuffixes.contains(where: name.hasSuffix)
            || hasChild(url, suffix: ".xctestrun") { return .testOutput }
        if runtimeCacheNames.contains(name) || runtimeCachePrefixes.contains(where: name.hasPrefix) {
            return .runtimeCache
        }
        if name == "swift-generated-sources" || xcodePrefixes.contains(where: name.hasPrefix)
            || isXcodeBuild(url) { return .xcodeBuild }
        return .other
    }

    /// Pasta com um arquivo `*<suffix>` na raiz (ex.: o runner de testes iOS
    /// que o Maestro compila numa pasta com nome de UUID traz um `.xctestrun`).
    static func hasChild(_ url: URL, suffix: String) -> Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.contains { $0.hasSuffix(suffix) } ?? false
    }

    /// Pasta de build do Xcode (`-derivedDataPath`): `info.plist` + `Build`,
    /// `ModuleCache.noindex` ou `Index.noindex` na raiz.
    /// Compara o nome exato da listagem: o APFS não diferencia maiúsculas, então
    /// `fileExists` casaria `Info.plist` + `build/` de um projeto Xcode comum.
    static func isXcodeBuild(_ url: URL) -> Bool {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return false }
        let has = Set(names)
        return has.contains("info.plist")
            && (has.contains("Build") || has.contains("ModuleCache.noindex") || has.contains("Index.noindex"))
    }

    /// Nome da linha. Sessões do Claude Code têm nome de UUID: mostra o projeto
    /// (a pasta acima, que o Claude Code nomeia pelo caminho dele).
    static func label(for url: URL, home: String = NSHomeDirectory()) -> String {
        let comps = url.pathComponents
        if let c = cursorIndex(comps) {
            // `<hex>` não diz nada: os 8 primeiros só distinguem uma sessão da outra.
            let rest = comps.dropFirst(c + 1).enumerated().map { $0.offset == 0 ? String($0.element.prefix(8)) : $0.element }
            return (["Cursor sandbox cache"] + (rest.isEmpty ? [] : [rest.joined(separator: "/")])).joined(separator: " · ")
        }
        guard let i = claudeIndex(comps) else { return url.lastPathComponent }
        guard i + 1 < comps.count else { return "Claude Code" }
        let encodedHome = home.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ".", with: "-")
        var project = comps[i + 1]
        if project.hasPrefix(encodedHome + "-") { project.removeFirst(encodedHome.count + 1) }
        return "Claude Code · " + project
    }
}
