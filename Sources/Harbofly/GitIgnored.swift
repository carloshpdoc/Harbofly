import Foundation

/// Pastas grandes que o git ignora dentro de um projeto e que não são build
/// conhecido: saída de script, download, dataset, backup. A limpeza só lista
/// builds com nome conhecido, então 45 GB num `logs/` ficavam invisíveis fora
/// do Mapa (achado do Carlos em 2026-12-21). Aqui elas aparecem como 🔵
/// informativo: o app não sabe se é dado do usuário, então nunca apaga.
///
/// Medido em 2026-12-21 nesta máquina: `git ls-files --ignored --directory` nos
/// 108 repos de ~/Development leva 2,5 s em série; medir as 587 pastas que não
/// são build leva ~5 s com o `du`.
extension DiskScanner {
    /// Abaixo disso não vale uma linha: a lista é para surpresas grandes.
    static let gitIgnoredMinBytes: Int64 = 1_000_000_000

    /// Repos (pasta com `.git`) dentro das raízes de projeto, até a mesma
    /// profundidade da busca de builds. Não desce em repo achado, em pasta de
    /// build, em pasta oculta nem em pasta tirada da busca, e não sai do volume.
    static func gitRepos(in roots: [URL], excluded: Set<String> = []) -> [URL] {
        var repos: [URL] = []
        var seen = Set<String>()
        for root in roots {
            guard let rootDevice = DevRoots.device(root.resolvingSymlinksInPath()) else { continue }
            func recurse(_ dir: URL, depth: Int) {
                if FileManager.default.fileExists(atPath: dir.appendingPathComponent(".git").path) {
                    if let id = DevRoots.identity(dir, followLink: false), seen.insert(id).inserted { repos.append(dir) }
                    return
                }
                guard depth < artifactScanDepth else { return }
                for name in subdirectories(of: dir.path) where !name.hasPrefix(".") && !artifactNames.contains(name) {
                    let item = dir.appendingPathComponent(name, isDirectory: true)
                    if DevRoots.isUnderExcluded(item.path, excluded) || DevRoots.device(item) != rootDevice { continue }
                    recurse(item, depth: depth + 1)
                }
            }
            recurse(root, depth: 0)
        }
        return repos
    }

    /// Pastas ignoradas pelo git no repo, inteiras (o git já junta a pasta quando
    /// tudo nela é ignorado). Falha do git = nenhuma: é só informativo.
    static func ignoredDirectories(in repo: URL) -> [URL]? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", repo.path, "ls-files", "-z", "--others", "--ignored", "--exclude-standard",
                       "--directory", "--no-empty-directory"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return parseIgnored(data, repo: repo)
    }

    /// Saída do `ls-files -z`: só as entradas que são pasta (terminam em `/`).
    static func parseIgnored(_ data: Data, repo: URL) -> [URL] {
        data.split(separator: 0).compactMap { raw in
            let rel = String(decoding: raw, as: UTF8.self)
            guard rel.hasSuffix("/"), rel.count > 1 else { return nil }
            return repo.appendingPathComponent(String(rel.dropLast()), isDirectory: true)
        }
    }

    /// Tira as que estão dentro de outra da lista (a de fora já conta tudo).
    static func outermost(_ urls: [URL]) -> [URL] {
        let paths = Set(urls.map(\.path))
        return urls.filter { u in
            var parent = u.deletingLastPathComponent()
            while parent.path.count > 1 {
                if paths.contains(parent.path) { return false }
                parent = parent.deletingLastPathComponent()
            }
            return true
        }
    }

    /// Candidatas a medir: as de fora, sem as que a busca de builds já trata
    /// (mesma regra: nome de build com o marcador do ecossistema) e sem as
    /// pastas tiradas da busca.
    static func gitIgnoredCandidates(_ dirs: [URL], excluded: Set<String>) -> [URL] {
        outermost(dirs).filter { !isBuildArtifact($0) && !DevRoots.isUnderExcluded($0.path, excluded) }
    }

    /// Depois de juntar tudo: a pasta ignorada que tem outros itens da limpeza
    /// dentro (um `.venv` seguro, uma worktree) fica só com o resto, para nada
    /// contar duas vezes; a que está dentro de outro item sai. Abaixo do mínimo
    /// depois do desconto, sai também. Observadas não entram na conta: são do
    /// usuário e podem conter qualquer coisa.
    static func reconcileGitIgnored(_ targets: [CleanTarget], home: String = NSHomeDirectory()) -> [CleanTarget] {
        let others: [(path: String, bytes: Int64)] = targets.compactMap { t in
            guard !t.isGitIgnored, t.tier != .watched else { return nil }
            // Linha cujo endereço não é o que ela mede não contém nada: o purgeável
            // aponta para a home, Docker e registros de worktree não são a pasta.
            let path = t.url.path
            if t.isDocker || t.worktreePrune || path == home || home.hasPrefix(path + "/") { return nil }
            return (t.isGitGC ? path + "/.git" : path, t.bytes)
        }
        return targets.compactMap { t in
            guard t.isGitIgnored else { return t }
            let path = t.url.path
            if others.contains(where: { path == $0.path || path.hasPrefix($0.path + "/") }) { return nil }
            // Só os de fora entre os de dentro: uma worktree já inclui o `.build` dela.
            let within = others.filter { $0.path.hasPrefix(path + "/") }
            let inner = within.filter { w in !within.contains { w.path.hasPrefix($0.path + "/") } }
                .reduce(Int64(0)) { $0 + $1.bytes }
            var r = t
            r.bytes = max(0, t.bytes - inner)
            return r.bytes >= gitIgnoredMinBytes ? r : nil
        }
    }
}
