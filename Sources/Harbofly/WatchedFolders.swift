import Foundation

/// Pastas que o usuário escolheu acompanhar na limpeza (seção "Observadas").
/// A linha é só leitura, e a pasta fica protegida das outras linhas da limpeza:
/// ver `blocksDelete` e `blocksAutomatic`.
/// Pedido do Carlos em 2026-12-21, depois de achar 45 GB num `logs/` de projeto
/// que nenhuma regra da limpeza cobria.
enum WatchedFolders {
    /// Cada pasta é medida inteira a cada scan: um teto evita que a lista vire
    /// um segundo mapa do disco.
    static let maxFolders = 20
    /// Variação mínima para o selo de crescimento (abaixo disso é ruído).
    static let minChange: Int64 = 100_000_000
    /// O selo compara com a medição mais antiga desta janela ("cresceu X em N dias").
    static let window: TimeInterval = 7 * 86_400
    /// Amostras mais velhas que isso são descartadas.
    static let keep: TimeInterval = 30 * 86_400

    /// As pastas são medidas em paralelo e cada medição lê, muda e regrava o mesmo
    /// dicionário: sem a trava, uma gravação apagava a da outra pasta.
    private static let lock = NSLock()

    static func paths(_ d: UserDefaults = .standard) -> [String] {
        d.stringArray(forKey: Prefs.watchedFolders) ?? []
    }

    /// Pasta que pode ser observada: existe, é pasta, e não é a raiz, a home nem
    /// algo acima dela (medir a home inteira a cada scan é o trabalho do Mapa).
    static func isAllowed(_ url: URL, home: URL) -> Bool {
        let path = url.resolvingSymlinksInPath().path
        let homePath = home.resolvingSymlinksInPath().path
        guard path != "/", path != homePath, !homePath.hasPrefix(path + "/") else { return false }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    enum AddResult { case added, duplicate, refused, full }

    static func add(_ url: URL, home: URL, defaults d: UserDefaults = .standard) -> AddResult {
        guard isAllowed(url, home: home) else { return .refused }
        lock.lock(); defer { lock.unlock() }
        let path = url.resolvingSymlinksInPath().path
        var list = paths(d)
        if list.contains(path) { return .duplicate }
        guard list.count < maxFolders else { return .full }
        list.append(path)
        d.set(list, forKey: Prefs.watchedFolders)
        return .added
    }

    static func remove(_ path: String, defaults d: UserDefaults = .standard) {
        lock.lock(); defer { lock.unlock() }
        d.set(paths(d).filter { $0 != path }, forKey: Prefs.watchedFolders)
        var all = allSamples(d)
        all[path] = nil
        d.set(all, forKey: Prefs.watchedSamples)
    }

    // MARK: proteção

    /// Apagar este item levaria uma pasta observada junto: é ela ou a contém (uma
    /// worktree com a pasta dentro). A limpeza recusa sempre, mesmo à mão.
    /// Docker, `git gc` e registros de worktree não apagam a pasta do endereço.
    static func blocksDelete(_ t: CleanTarget, watched: [String]) -> Bool {
        guard !watched.isEmpty, !t.isDocker, !t.isGitGC, !t.worktreePrune else { return false }
        let path = t.url.resolvingSymlinksInPath().path
        return watched.contains { $0 == path || $0.hasPrefix(path + "/") }
    }

    /// O que roda sem a pessoa escolher item a item (auto-clean, `harbofly clean`)
    /// também não mexe no que está dentro. À mão continua valendo: senão observar
    /// ~/Development impediria limpar qualquer build.
    static func blocksAutomatic(_ t: CleanTarget, watched: [String]) -> Bool {
        if blocksDelete(t, watched: watched) { return true }
        guard !watched.isEmpty, !t.isDocker else { return false }
        let path = t.url.resolvingSymlinksInPath().path
        return watched.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    // MARK: tamanho ao longo do tempo

    /// (quando, bytes). Uma por dia no máximo: a última medição do dia vale.
    typealias Sample = (at: TimeInterval, bytes: Int64)

    static func appending(_ samples: [Sample], bytes: Int64, now: TimeInterval) -> [Sample] {
        let day = floor(now / 86_400)
        var out = samples.filter { now - $0.at <= keep && floor($0.at / 86_400) != day }
        out.append((now, bytes))
        return out.sorted { $0.at < $1.at }
    }

    /// Variação contra a medição mais antiga da janela, se ela tem pelo menos um
    /// dia e a diferença passa do mínimo. `days` é a distância até ela.
    static func change(_ samples: [Sample], bytes: Int64, now: TimeInterval) -> (delta: Int64, days: Int)? {
        guard let base = samples.first(where: { now - $0.at <= window && now - $0.at >= 86_400 }) else { return nil }
        let delta = bytes - base.bytes
        guard abs(delta) >= minChange else { return nil }
        return (delta, max(1, Int((now - base.at) / 86_400)))
    }

    /// Última medição conhecida (para mostrar algo quando a de agora não deu).
    static func lastKnown(_ path: String, defaults d: UserDefaults = .standard) -> Sample? {
        samples(path, defaults: d).last
    }

    static func samples(_ path: String, defaults d: UserDefaults = .standard) -> [Sample] {
        (allSamples(d)[path] ?? []).compactMap { $0.count == 2 ? ($0[0], Int64($0[1])) : nil }
    }

    /// Grava a medição de agora e devolve a variação contra a semana. Pasta que
    /// deixou de ser observada durante a medição não é gravada.
    @discardableResult
    static func record(_ path: String, bytes: Int64, now: TimeInterval = Date().timeIntervalSince1970,
                       defaults d: UserDefaults = .standard) -> (delta: Int64, days: Int)? {
        lock.lock(); defer { lock.unlock() }
        guard paths(d).contains(path) else { return nil }
        let old = samples(path, defaults: d)
        let result = change(old, bytes: bytes, now: now)
        var all = allSamples(d)
        all[path] = appending(old, bytes: bytes, now: now).map { [$0.at, Double($0.bytes)] }
        d.set(all, forKey: Prefs.watchedSamples)
        return result
    }

    private static func allSamples(_ d: UserDefaults) -> [String: [[Double]]] {
        d.dictionary(forKey: Prefs.watchedSamples) as? [String: [[Double]]] ?? [:]
    }
}
