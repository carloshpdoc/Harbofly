import Foundation

/// Lógica pura (sem disco) que decide quais versões instaladas podem sair.
/// Separada dos scanners pra ser testável: errar aqui apaga a versão em uso.
enum DevVersions {

    /// Componentes numéricos da primeira sequência "1.2.3" do nome.
    /// "v24.12.0" → [24,12,0]; "cpython-3.10.19-macos" → [3,10,19];
    /// "2026.11.13-eacade1" → [2026,11,13]; sem dígitos → [].
    static func numeric(_ name: String) -> [Int] {
        var parts: [Int] = []
        var current = ""
        var started = false
        for ch in name {
            if ch.isASCII, ch.isNumber {
                current.append(ch)
                started = true
            } else if ch == ".", started, !current.isEmpty {
                parts.append(Int(current) ?? 0)
                current = ""
            } else if started {
                break
            }
        }
        if !current.isEmpty { parts.append(Int(current) ?? 0) }
        return parts
    }

    /// `a` é mais nova que `b`? Compara componente a componente; empate no
    /// prefixo comum → a mais longa é a mais nova (24.1.1 > 24.1).
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = numeric(a), y = numeric(b)
        for (p, q) in zip(x, y) where p != q { return p > q }
        if x.count != y.count { return x.count > y.count }
        return a > b   // desempate estável pelo nome
    }

    /// Versões de uma ferramenta que se atualiza sozinha (Claude Code, Cursor
    /// agent, Codex): fica a em uso + a mais nova; o resto pode sair.
    /// Sem nenhuma versão em uso identificada, não oferece nada — sem saber
    /// qual está ativa, não dá pra garantir que não é ela.
    static func agentVersionsToOffer(installed: [String], inUse: Set<String>) -> [String] {
        let known = inUse.intersection(installed)
        guard !known.isEmpty, let newest = installed.max(by: { isNewer($1, than: $0) }) else { return [] }
        let keep = known.union([newest])
        return installed.filter { !keep.contains($0) }.sorted { isNewer($1, than: $0) }
    }

    /// Versões que algum processo está executando agora: o executável mora em
    /// `<dir>/<versão>/…` (ou é o próprio `<dir>/<versão>`, como no Claude Code).
    /// O worker do app Cursor roda o `node` da versão com que abriu, mesmo depois
    /// de o symlink passar a apontar para uma mais nova.
    static func versionsRunning(executables: [String], under dir: String) -> Set<String> {
        let base = dir.hasSuffix("/") ? dir : dir + "/"
        return Set(executables.compactMap { path in
            guard path.hasPrefix(base) else { return nil }
            return path.dropFirst(base.count).split(separator: "/").first.map(String.init)
        })
    }

    /// Versões de um agente a manter: a ativa (pelo link ou pelo lock de sessão)
    /// mais as que algum processo roda. nil = a ativa não foi identificada, e aí
    /// nada é oferecido: um processo rodando não faz as vezes da ativa (um daemon
    /// antigo vivo deixaria a ativa de verdade ser oferecida).
    static func agentVersionsToKeep(active: Set<String>, running: Set<String>, installed: [String]) -> Set<String>? {
        guard !active.isDisjoint(with: installed) else { return nil }
        return active.union(running)
    }

    /// Runtimes (Node, Python, tuist…): dentro da mesma série (os primeiros
    /// `seriesDepth` números: 1 = major, 2 = major.minor) fica a mais nova; as
    /// superadas podem sair. As em uso nunca saem. Nome sem número fica.
    static func runtimeVersionsToOffer(installed: [String], inUse: Set<String>,
                                       seriesDepth: Int) -> [(version: String, newer: String)] {
        var bySeries: [String: [String]] = [:]
        for v in installed {
            guard let key = seriesKey(v, depth: seriesDepth) else { continue }
            bySeries[key, default: []].append(v)
        }
        var out: [(String, String)] = []
        for (_, versions) in bySeries where versions.count > 1 {
            guard let newest = versions.max(by: { isNewer($1, than: $0) }) else { continue }
            for v in versions where v != newest && !inUse.contains(v) {
                out.append((v, newest))
            }
        }
        return out.sorted { isNewer($1.0, than: $0.0) }
    }

    /// Série de uma versão: o que vem ANTES dos números (distribuição/interpretador:
    /// "pypy", "temurin-", "cpython-"), os primeiros `depth` números e o que vem
    /// DEPOIS (arquitetura/variante: "-macos-aarch64-none", "t" free-threaded).
    /// Só versões com a mesma chave se comparam. Sem números suficientes → nil.
    static func seriesKey(_ name: String, depth: Int) -> String? {
        let nums = numeric(name)
        guard depth > 0, nums.count >= depth,
              let start = name.firstIndex(where: { $0.isASCII && $0.isNumber }) else { return nil }
        // Fim da sequência numérica (dígitos e pontos a partir do 1º dígito).
        var end = start
        while end < name.endIndex, name[end].isASCII, name[end].isNumber || name[end] == "." {
            end = name.index(after: end)
        }
        let before = name[..<start], after = name[end...]
        return "\(before)|\(nums.prefix(depth).map(String.init).joined(separator: "."))|\(after)"
    }

    /// Normaliza nome pra comparar pasta com app: minúsculas, só letras e dígitos.
    static func normalized(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// A pasta de ~/Library/Application Support pertence a algum app instalado?
    /// Casa por bundle-id exato, por nome do app (inclusive prefixo, como
    /// "BambuStudioBeta" ↔ "BambuStudio"), ou por pedaço do bundle-id
    /// ("Google" ↔ com.google.Chrome). Pastas da Apple contam como do sistema.
    /// Erra pro lado do "pertence": o aviso de sobra só aparece sem nenhum casamento.
    static func belongsToInstalledApp(folder: String, bundleIDs: Set<String>, appNames: Set<String>) -> Bool {
        let f = folder.lowercased()
        if f.hasPrefix("com.apple.") || f == "apple" { return true }
        if bundleIDs.contains(where: { $0.lowercased() == f }) { return true }
        let nf = normalized(folder)
        guard nf.count >= 3 else { return true }   // nome curto demais pra julgar
        for name in appNames {
            let na = normalized(name)
            guard na.count >= 3 else { continue }
            if na == nf || na.hasPrefix(nf) || nf.hasPrefix(na) { return true }
        }
        for id in bundleIDs {
            let comps = id.lowercased().split(separator: ".").map { normalized(String($0)) }
            if comps.contains(nf) { return true }
        }
        return false
    }
}
