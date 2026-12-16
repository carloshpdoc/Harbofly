import Foundation

/// De onde veio uma limpeza. Gravado em cada entrada do CleanLog: alimenta o
/// resumo do ano ("a limpeza automática trabalhou N vezes") e o sync da conta.
enum CleanSource: String, CaseIterable {
    case manual, quick, auto, duplicates, clone, uninstall, simulators, runtimes, crossvolume, cli
}

/// Registro persistente de cada limpeza (manual, automática, duplicatas e CLI).
/// Fonte única do painel de histórico: quem limpa chama `record(...)`, que
/// também mantém o total acumulado (`Prefs.totalFreedBytes`).
enum CleanLog {
    struct Entry: Equatable {
        /// Identificador estável da entrada (dedup no sync entre Macs).
        let id: String
        let ts: Double
        let bytes: Int64
        let count: Int
        /// Bytes por categoria genérica (só as top 5 de cada limpeza).
        let cats: [String: Int64]
        let source: CleanSource
    }

    /// Teto generoso: ~1 KB por entrada, anos de uso sem pesar no defaults.
    static let maxEntries = 1000
    /// Categorias guardadas por entrada (as maiores).
    static let maxCategoriesPerEntry = 5

    static func record(bytes: Int64, count: Int, byCategory: [String: Int64], source: CleanSource,
                       now: Double = Date().timeIntervalSince1970,
                       defaults d: UserDefaults = .standard) {
        guard bytes > 0 else { return }
        d.set(Int(d.integer(forKey: Prefs.totalFreedBytes)) + Int(bytes),
              forKey: Prefs.totalFreedBytes)
        var cats: [String: Double] = [:]
        for (k, v) in byCategory.sorted(by: { $0.value > $1.value }).prefix(maxCategoriesPerEntry) {
            cats[k] = Double(v)
        }
        var hist = d.array(forKey: Prefs.cleanHistory) as? [[String: Any]] ?? []
        hist.insert(["id": UUID().uuidString,
                     "ts": now,
                     "bytes": Double(bytes),
                     "count": count,
                     "cats": cats,
                     "src": source.rawValue], at: 0)
        d.set(Array(hist.prefix(maxEntries)), forKey: Prefs.cleanHistory)
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    /// Avisado quando o histórico muda (limpeza nova ou sync), pro sync e a UI.
    static let didChange = Notification.Name("harbofly.cleanLogDidChange")

    /// Entradas deste Mac, mais novas primeiro.
    static func entries(defaults d: UserDefaults = .standard) -> [Entry] {
        parse(d.array(forKey: Prefs.cleanHistory) as? [[String: Any]] ?? [])
    }

    /// Deste Mac + dos outros Macs da conta (vazio sem conta), mais novas primeiro.
    static func allEntries(defaults d: UserDefaults = .standard) -> [Entry] {
        (entries(defaults: d) + RemoteLog.entries(defaults: d)).sorted { $0.ts > $1.ts }
    }

    /// Entradas gravadas antes da 1.18 não têm `id` nem `src`: o id é derivado
    /// do timestamp (estável entre leituras) e a origem fica "manual" (antes da
    /// 1.18 o app não distinguia).
    static func parse(_ hist: [[String: Any]]) -> [Entry] {
        hist.compactMap { e in
            guard let ts = e["ts"] as? Double, let bytes = e["bytes"] as? Double else { return nil }
            let cats = (e["cats"] as? [String: Double] ?? [:]).mapValues { Int64($0) }
            let id = (e["id"] as? String) ?? legacyID(ts: ts)
            let source = (e["src"] as? String).flatMap(CleanSource.init(rawValue:)) ?? .manual
            return Entry(id: id, ts: ts, bytes: Int64(bytes),
                         count: (e["count"] as? Int) ?? Int(e["count"] as? Double ?? 0),
                         cats: cats, source: source)
        }
    }

    static let legacyPrefix = "legacy-"

    /// Id determinístico de uma entrada antiga (sem `id` gravado).
    static func legacyID(ts: Double) -> String {
        "\(legacyPrefix)\(Int64((ts * 1000).rounded()))"
    }
}

/// Momentos em que o usuário abriu a janela do app (não só quando limpou):
/// base de "horas e dias em que você usa" no resumo do ano. Local, sem nada
/// além do timestamp.
enum ScanLog {
    static let maxEntries = 2000
    /// No máx 1 registro por hora — vários scans seguidos contam uma vez.
    static let minInterval = 3_600.0

    static func record(now: Double = Date().timeIntervalSince1970,
                       defaults d: UserDefaults = .standard) {
        var raw = d.array(forKey: Prefs.scanHistory) as? [Double] ?? []
        if let last = raw.first, now - last < minInterval { return }
        raw.insert(now, at: 0)
        d.set(Array(raw.prefix(maxEntries)), forKey: Prefs.scanHistory)
    }

    /// Mais novos primeiro.
    static func timestamps(defaults d: UserDefaults = .standard) -> [Double] {
        d.array(forKey: Prefs.scanHistory) as? [Double] ?? []
    }
}

/// Afinidade do usuário por categoria, derivada do histórico local (CleanLog) —
/// 100% determinístico, offline, sem storage novo. Base das sugestões
/// personalizadas (ex.: "você já limpou isto N×" no alerta de crescimento).
enum Affinity {
    /// Nº de limpezas passadas que incluíram esta categoria. O CleanLog guarda
    /// as top-5 categorias por limpeza, então é um piso (quem limpa muito dessa
    /// categoria aparece bastante). Nunca negativo.
    static func cleanCount(category: String) -> Int {
        CleanLog.entries().reduce(0) { $0 + ($1.cats[category] != nil ? 1 : 0) }
    }
}

/// Snapshots do tamanho da paisagem (categoria -> bytes) ao longo do tempo.
/// Base da detecção de crescimento: diffar o agora contra um snapshot antigo
/// revela o que encheu o disco em silêncio (um `~/.git` novo, o `uv` crescendo).
enum SizeLog {
    struct Snap { let ts: Double; let cats: [String: Int64]; let measures: Set<String> }
    static let maxSnaps = 60
    /// Categorias que só passaram a ser medidas numa versão nova do app. Cada
    /// snapshot grava quais destas a versão dele sabia medir: sem isso, a 1ª
    /// medição depois de atualizar parece "apareceu do nada" e dispara um
    /// alerta de crescimento falso. Ao criar um scanner novo, inclua a
    /// categoria aqui.
    static let versionedCategories: Set<String> = [
        "worktree",
        // 1.18: updaters de apps, versões antigas de agentes de IA, Xcode/Claude
        "AppUpdater", "ClaudeCode", "CursorAgent", "Codex",
        "vm_bundles", "AppInstallationBinaryDeltas", "Toolchains-disabled",
        // 1.18.1: caches que saíram de "não reconhecido" (só os >= 500 MB eram listados)
        "Mozilla.sccache", "ccache", "vscode-cpptools", "dotslash", "puccinialin", "copilot",
        "claude-cli-nodejs", "pypoetry", "Firefox", "BraveSoftware", "com.brave.Browser", "Arc",
        "company.thebrowser.Browser", "net.imput.helium", "com.spotify.client",
        // 1.18.2: sobras em pastas temporárias
        "TempClaude", "TempXcode", "TempTests", "TempRuntime", "TempLog", "TempOther",
        // 1.18.4: cache do sandbox do Cursor e versões do agente do app Cursor
        "TempCursor", "CursorAgentApp",
    ]
    /// Mesma ideia pra categorias de nome dinâmico (uma por app ou runtime).
    static let versionedPrefixes: [String] = ["appsupport:", "runtime:"]
    /// Build artifacts passaram a ser procurados em mais pastas na 1.18.4
    /// (DevRoots, e o `target` do cargo mais fundo): uma medição de antes não
    /// serve de base, senão o `target` de um projeto fora de ~/Development
    /// pareceria ter aparecido do nada.
    static let artifactScopeKey = "artifacts:1.18.4"

    /// Chave de versão da categoria (ela mesma ou o prefixo), ou nil se a
    /// categoria sempre foi medida.
    static func versionKey(_ cat: String) -> String? {
        if versionedCategories.contains(cat) { return cat }
        if DiskScanner.artifactNames.contains(cat) { return artifactScopeKey }
        return versionedPrefixes.first { cat.hasPrefix($0) }
    }

    /// Nome pra exibir no alerta (sem o prefixo técnico).
    static func displayName(_ cat: String) -> String {
        guard let p = versionedPrefixes.first(where: { cat.hasPrefix($0) }) else { return cat }
        return String(cat.dropFirst(p.count))
    }
    /// No máx 1 snapshot a cada 6h — vários scans/dia não incham o defaults.
    static let minInterval = 21_600.0

    static func record(_ cats: [String: Int64], now: Double) {
        guard !cats.isEmpty else { return }
        let d = UserDefaults.standard
        var raw = d.array(forKey: Prefs.sizeHistory) as? [[String: Any]] ?? []
        if let lastTs = raw.first?["ts"] as? Double, now - lastTs < minInterval { return }
        raw.insert(["ts": now, "cats": cats.mapValues { Double($0) },
                    "measures": (Array(versionedCategories) + versionedPrefixes + [artifactScopeKey]).sorted()], at: 0)
        d.set(Array(raw.prefix(maxSnaps)), forKey: Prefs.sizeHistory)
    }

    /// Mais novos primeiro.
    static func snaps() -> [Snap] {
        let raw = UserDefaults.standard.array(forKey: Prefs.sizeHistory) as? [[String: Any]] ?? []
        return raw.compactMap { e in
            guard let ts = e["ts"] as? Double else { return nil }
            let cats = (e["cats"] as? [String: Double] ?? [:]).mapValues { Int64($0) }
            // Snapshot antigo não tem a chave: não media nenhuma categoria nova.
            let measures = Set(e["measures"] as? [String] ?? [])
            return Snap(ts: ts, cats: cats, measures: measures)
        }
    }

    /// Snapshot mais antigo com pelo menos `minAgeDays` de idade (baseline do diff).
    static func baseline(now: Double, minAgeDays: Double) -> Snap? {
        snaps().filter { now - $0.ts >= minAgeDays * 86_400 }.last
    }
}

/// Agregados do histórico pro painel "Histórico" e pro card de recap.
struct CleanStats {
    /// "Desde <data do 1º registro>" só vale se o total for o próprio histórico.
    var totalIsSinceFirstEntry: Bool { firstTs != nil && totalBytes <= historyBytes }

    /// Vida toda — inclui limpezas anteriores ao histórico detalhado.
    let totalBytes: Int64
    let cleanCount: Int
    let biggestBytes: Int64
    let last30dBytes: Int64
    let topVillain: (name: String, bytes: Int64)?
    let firstTs: Double?
    /// Soma do histórico detalhado (o total vitalício pode incluir limpezas
    /// anteriores a ele).
    let historyBytes: Int64
    /// Últimas 12 semanas, da mais antiga pra atual.
    let weekly: [Int64]

    /// Valor equivalente em SSD da Apple que você deixou de comprar, na moeda da
    /// sua região (ver SSDPricing). Offline, atualizável por release.
    var savedMoney: Double { Double(totalBytes) * SSDPricing.perByte }

    static func compute() -> CleanStats {
        let entries = CleanLog.allEntries()
        // Total vitalício deste Mac + o histórico dos outros Macs da conta.
        let total = Int64(UserDefaults.standard.integer(forKey: Prefs.totalFreedBytes))
            + RemoteLog.entries().reduce(Int64(0)) { $0 + $1.bytes }
        let now = Date().timeIntervalSince1970
        var villains: [String: Int64] = [:]
        var weekly = [Int64](repeating: 0, count: 12)
        for e in entries {
            for (k, v) in e.cats { villains[k, default: 0] += v }
            let weeksAgo = Int((now - e.ts) / 604_800)
            if weeksAgo >= 0 && weeksAgo < 12 { weekly[11 - weeksAgo] += e.bytes }
        }
        let historyBytes = entries.reduce(Int64(0)) { $0 + $1.bytes }
        return CleanStats(
            totalBytes: max(total, historyBytes),
            cleanCount: entries.count,
            biggestBytes: entries.map(\.bytes).max() ?? 0,
            last30dBytes: entries.filter { now - $0.ts < 2_592_000 }.reduce(0) { $0 + $1.bytes },
            topVillain: villains.max(by: { $0.value < $1.value }).map { ($0.key, $0.value) },
            firstTs: entries.last?.ts,
            historyBytes: historyBytes,
            weekly: weekly)
    }
}

/// Preço de tabela da Apple por upgrade de SSD, por região, na moeda local.
/// Fonte: tabela pública do site (`PriceFeed`), baixada periodicamente e
/// guardada; a tabela abaixo é a reserva (sem rede, arquivo inválido). A
/// requisição não leva nada do usuário: o preço é escolhido aqui, no Mac.
/// Preços = tier de 512 GB de upgrade no Apple Store de cada região.
enum SSDPricing {
    /// (preço por 512 GB de upgrade, código da moeda).
    static let table: [String: (price: Double, currency: String)] = [
        "US": (200, "USD"),
        "BR": (1500, "BRL"),
        "GB": (200, "GBP"),
        "DE": (230, "EUR"), "FR": (230, "EUR"), "ES": (230, "EUR"),
        "IT": (230, "EUR"), "PT": (230, "EUR"), "NL": (230, "EUR"), "IE": (230, "EUR"),
        "CA": (250, "CAD"),
        "AU": (300, "AUD"),
        "JP": (30000, "JPY"),
        "CN": (1500, "CNY"),
        "IN": (20000, "INR"),
        "MX": (4000, "MXN"),
    ]
    static let fallback: (price: Double, currency: String) = (200, "USD")

    /// Preço/moeda da região atual: tabela baixada, se válida; senão a embutida.
    static var current: (price: Double, currency: String) {
        let region = Locale.current.region?.identifier ?? "US"
        if let feed = PriceFeed.cached(), let p = feed.regions[region] { return (p.price, p.currency) }
        return table[region] ?? fallback
    }
    /// Valor por byte recuperado (preço de 512 GB ÷ 512 GB).
    static var perByte: Double { current.price / (512.0 * 1_000_000_000.0) }
    /// Mês de referência dos preços da tabela baixada (nil = tabela embutida).
    static var sourceDate: String? { PriceFeed.cached()?.updated }
}

/// Tabela pública de preços de SSD (harbofly.app/ssd-prices.json). O app só
/// baixa o arquivo — sem país, modelo, id ou qualquer dado — e escolhe o preço
/// localmente. Valores fora do plausível são descartados, pra um arquivo errado
/// nunca virar "você economizou R$ 2 milhões".
enum PriceFeed {
    static let url = URL(string: "https://harbofly.app/ssd-prices.json")!
    /// Intervalo mínimo entre downloads.
    static let refreshInterval: TimeInterval = 7 * 86_400
    static let supportedSchema = 1
    /// Faixa aceita em relação ao preço embutido da mesma região.
    static let plausibleRange: ClosedRange<Double> = 0.25...4

    struct Region: Equatable { let price: Double; let currency: String }
    struct Feed: Equatable {
        /// "2026-12" — mês da fonte, exibido como referência.
        let updated: String
        let regions: [String: Region]
    }

    /// Lê e valida o JSON. Regiões inválidas são descartadas uma a uma; nil se
    /// o arquivo inteiro não serve (schema desconhecido, nenhuma região válida).
    static func parse(_ data: Data) -> Feed? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["schema"] as? Int) == supportedSchema,
              let updated = root["updated"] as? String, updated.count <= 20,
              let raw = root["regions"] as? [String: [String: Any]] else { return nil }
        var regions: [String: Region] = [:]
        for (code, r) in raw {
            guard code.count == 2, let price = (r["price"] as? NSNumber)?.doubleValue,
                  let currency = r["currency"] as? String, currency.count == 3,
                  price.isFinite, price > 0 else { continue }
            if let builtIn = SSDPricing.table[code] {
                // Moeda trocada ou preço fora da faixa: fica a embutida.
                guard currency == builtIn.currency,
                      plausibleRange.contains(price / builtIn.price) else { continue }
            } else {
                guard price < 1_000_000 else { continue }
            }
            regions[code] = Region(price: price, currency: currency)
        }
        return regions.isEmpty ? nil : Feed(updated: updated, regions: regions)
    }

    /// Tabela guardada da última vez (já validada no download, revalidada aqui).
    static func cached(defaults d: UserDefaults = .standard) -> Feed? {
        guard let data = d.data(forKey: Prefs.ssdPriceFeed) else { return nil }
        return parse(data)
    }

    /// Baixa se a última tentativa bem-sucedida tiver mais de `refreshInterval`.
    /// Sem cookies nem cache compartilhado; falha em silêncio (fica a anterior).
    static func refreshIfDue(defaults d: UserDefaults = .standard, now: Date = Date()) {
        let last = d.double(forKey: Prefs.ssdPriceFeedFetchedAt)
        guard now.timeIntervalSince1970 - last >= refreshInterval else { return }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession(configuration: config).dataTask(with: req) { data, resp, _ in
            guard let data, (resp as? HTTPURLResponse)?.statusCode == 200,
                  parse(data) != nil else { return }
            d.set(data, forKey: Prefs.ssdPriceFeed)
            d.set(now.timeIntervalSince1970, forKey: Prefs.ssdPriceFeedFetchedAt)
        }.resume()
    }
}

/// "US$ 117" / "R$ 550" — na moeda da região atual (preço de SSD da Apple),
/// agrupamento pelo locale. Passe `code` pra forçar outra moeda.
func fmtMoney(_ value: Double, code: String = SSDPricing.current.currency) -> String {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.currencyCode = code
    f.maximumFractionDigits = 0
    return f.string(from: NSNumber(value: value)) ?? "\(code) \(Int(value))"
}
