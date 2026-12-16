import Foundation

/// "Seu ano no Harbofly": agregados de um ano civil a partir do histórico local
/// (CleanLog + ScanLog). Lógica pura, sem disco nem UI, pra ser testável.
struct YearRecap: Equatable {
    enum HourBucket: String { case morning, afternoon, evening, night }
    enum Profile: String { case apple, web, ai, general }

    let year: Int
    let totalBytes: Int64
    let cleanCount: Int
    /// Dias distintos com pelo menos uma limpeza.
    let activeDays: Int
    let biggestBytes: Int64
    let biggestTs: Double
    let topCategory: String?
    let topCategoryBytes: Int64
    /// 1...12, mês com mais bytes liberados.
    let topMonth: Int?
    /// 1 = domingo ... 7 = sábado (Calendar.component(.weekday)), dia em que mais usa.
    let topWeekday: Int?
    let topHourBucket: HourBucket?
    let autoCount: Int
    let autoBytes: Int64
    /// Primeira limpeza registrada no ano (o histórico pode começar no meio do ano).
    let firstTs: Double
    let profile: Profile

    /// Categorias que indicam cada perfil (nomes genéricos do CleanLog).
    static let profileCategories: [Profile: Set<String>] = [
        .apple: ["DerivedData", "Archives", "simulators", "simRuntimes", "org.swift.swiftpm",
                 "CocoaPods", "XCTestDevices", "AppInstallationBinaryDeltas",
                 "Toolchains-disabled", "iOS DeviceSupport", "CoreSimulator"],
        .web: ["node_modules", ".npm", "npm", "pnpm", "Yarn", ".next", "_cacache", "Bun"],
        .ai: ["ClaudeCode", "CursorAgent", "CursorAgentApp", "Codex", "vm_bundles", "huggingface", "models", "Ollama"],
    ]
    /// Fatia mínima dos bytes do ano pra cravar um perfil; abaixo disso, "generalista".
    static let profileMinShare = 0.25

    /// Recap do `year`, ou nil se não houve limpeza nesse ano.
    static func compute(year: Int, entries: [CleanLog.Entry], scans: [Double],
                        calendar cal: Calendar = .current) -> YearRecap? {
        let inYear = entries.filter { cal.component(.year, from: date($0.ts)) == year }
        guard let biggest = inYear.max(by: { $0.bytes < $1.bytes }),
              let first = inYear.min(by: { $0.ts < $1.ts }) else { return nil }

        let total = inYear.reduce(Int64(0)) { $0 + $1.bytes }
        var byCat: [String: Int64] = [:]
        var byMonth: [Int: Int64] = [:]
        var days = Set<DateComponents>()
        for e in inYear {
            for (k, v) in e.cats { byCat[k, default: 0] += v }
            let d = date(e.ts)
            byMonth[cal.component(.month, from: d), default: 0] += e.bytes
            days.insert(cal.dateComponents([.year, .month, .day], from: d))
        }
        let top = byCat.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }

        // "Quando você usa": aberturas da janela (ScanLog) + limpezas do ano.
        let moments = scans.filter { cal.component(.year, from: date($0)) == year } + inYear.map(\.ts)
        var weekdays: [Int: Int] = [:], buckets: [HourBucket: Int] = [:]
        for ts in moments {
            let d = date(ts)
            weekdays[cal.component(.weekday, from: d), default: 0] += 1
            buckets[bucket(hour: cal.component(.hour, from: d)), default: 0] += 1
        }
        let auto = inYear.filter { $0.source == .auto }

        return YearRecap(
            year: year,
            totalBytes: total,
            cleanCount: inYear.count,
            activeDays: days.count,
            biggestBytes: biggest.bytes,
            biggestTs: biggest.ts,
            topCategory: top?.key,
            topCategoryBytes: top?.value ?? 0,
            topMonth: byMonth.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key,
            topWeekday: weekdays.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key,
            topHourBucket: buckets.max { $0.value != $1.value ? $0.value < $1.value
                                                             : $0.key.rawValue > $1.key.rawValue }?.key,
            autoCount: auto.count,
            autoBytes: auto.reduce(Int64(0)) { $0 + $1.bytes },
            firstTs: first.ts,
            profile: profile(byCategory: byCat, total: total))
    }

    static func bucket(hour: Int) -> HourBucket {
        switch hour {
        case 5..<12: return .morning
        case 12..<18: return .afternoon
        case 18..<23: return .evening
        default: return .night
        }
    }

    static func profile(byCategory: [String: Int64], total: Int64) -> Profile {
        guard total > 0 else { return .general }
        let scored = profileCategories.map { p, cats in
            (p, byCategory.filter { cats.contains($0.key) }.values.reduce(Int64(0), +))
        }
        guard let best = scored.max(by: { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.rawValue > $1.0.rawValue }),
              Double(best.1) / Double(total) >= profileMinShare else { return .general }
        return best.0
    }

    /// Ano que o recap mostra agora: dezembro mostra o ano corrente; janeiro
    /// ainda mostra o ano que acabou. Fora disso, nil (o recap fica guardado).
    static func seasonYear(now: Date = Date(), calendar cal: Calendar = .current) -> Int? {
        let y = cal.component(.year, from: now), m = cal.component(.month, from: now)
        if m == 12 { return y }
        if m == 1 { return y - 1 }
        return nil
    }

    /// Dia de dezembro a partir do qual o app convida a abrir o recap.
    static let promptStartDay = 15

    /// O convite (faixa no app) aparece de 15/dez a 31/jan.
    static func promptDue(now: Date = Date(), calendar cal: Calendar = .current) -> Bool {
        let m = cal.component(.month, from: now), d = cal.component(.day, from: now)
        return (m == 12 && d >= promptStartDay) || m == 1
    }

    private static func date(_ ts: Double) -> Date { Date(timeIntervalSince1970: ts) }
}
