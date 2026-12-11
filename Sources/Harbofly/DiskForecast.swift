import Foundation

/// Previsão de "quando o disco chega ao limite do alerta", só com dados locais:
/// uma amostra de espaço livre a cada 6 h, guardada no Mac da pessoa (nunca sai
/// pro analytics). Nada é previsto antes de `minSpanDays` de histórico.
enum DiskForecast {
    struct Sample: Equatable { let ts: Double; let free: Int64; let total: Int64 }

    enum Result: Equatable {
        /// Histórico curto demais; faltam `daysLeft` dias de coleta.
        case collecting(daysLeft: Int)
        /// O espaço livre não está caindo na janela (ou cai devagar demais pra
        /// chegar ao limite em `horizonDays`).
        case stable
        /// Já está abaixo do limite: quem avisa é o alerta de disco baixo.
        case belowThreshold
        /// Chega ao limite em ~`days` dias, no ritmo de `bytesPerWeek` a menos.
        case filling(days: Int, bytesPerWeek: Int64)
    }

    static let minInterval = 21_600.0          // 1 amostra a cada 6 h
    static let maxSamples = 360                // 90 dias
    static let windowDays = 30.0               // ritmo das últimas semanas
    static let minSpanDays = 14.0
    static let minSamples = 20
    static let horizonDays = 365.0
    /// Previsão curta o bastante pra aparecer no cabeçalho.
    static let headerDays = 90
    /// Abaixo disso, notifica antes do alerta de disco baixo.
    static let notifyDays = 14
    static let notificationID = "harbofly.forecast"
    /// No máx 1 notificação de previsão por semana.
    static let notifyInterval = 7 * 86_400.0

    // MARK: armazenamento

    static func record(free: Int64, total: Int64, now: Double = Date().timeIntervalSince1970,
                       defaults d: UserDefaults = .standard) {
        guard free >= 0, total > 0, free <= total else { return }
        var raw = d.array(forKey: Prefs.freeSpaceHistory) as? [[Double]] ?? []
        if let last = raw.first?.first, now - last < minInterval { return }
        raw.insert([now, Double(free), Double(total)], at: 0)
        d.set(Array(raw.prefix(maxSamples)), forKey: Prefs.freeSpaceHistory)
    }

    /// Mais novas primeiro.
    static func samples(defaults d: UserDefaults = .standard) -> [Sample] {
        (d.array(forKey: Prefs.freeSpaceHistory) as? [[Double]] ?? []).compactMap {
            guard $0.count == 3, $0[2] > 0 else { return nil }
            return Sample(ts: $0[0], free: Int64($0[1]), total: Int64($0[2]))
        }
    }

    // MARK: cálculo (puro, testável)

    /// `threshold` = fração livre do alerta de disco baixo (ex.: 0.1).
    static func forecast(_ samples: [Sample], threshold: Double,
                         now: Double = Date().timeIntervalSince1970) -> Result {
        guard let latest = samples.max(by: { $0.ts < $1.ts }) else {
            return .collecting(daysLeft: Int(minSpanDays))
        }
        let oldest = samples.min { $0.ts < $1.ts }!.ts
        let span = (latest.ts - oldest) / 86_400
        if span < minSpanDays || samples.count < minSamples {
            return .collecting(daysLeft: max(1, Int((minSpanDays - span).rounded(.up))))
        }
        let limit = Int64(threshold * Double(latest.total))
        if latest.free < limit { return .belowThreshold }

        let window = samples.filter { latest.ts - $0.ts <= windowDays * 86_400 }
        guard window.count >= 2, let slope = theilSen(window), slope < 0 else { return .stable }
        let days = Double(latest.free - limit) / -slope / 86_400
        guard days.isFinite, days <= horizonDays else { return .stable }
        return .filling(days: max(1, Int(days.rounded())), bytesPerWeek: Int64(-slope * 7 * 86_400))
    }

    /// Mediana das inclinações entre todos os pares (bytes por segundo). Robusta
    /// a degraus isolados: uma limpeza grande ou um snapshot do Time Machine
    /// sumindo não viram "o disco está esvaziando".
    static func theilSen(_ samples: [Sample]) -> Double? {
        var slopes: [Double] = []
        for i in samples.indices {
            for j in samples.indices where j > i {
                let dt = samples[j].ts - samples[i].ts
                guard abs(dt) >= 3_600 else { continue }
                slopes.append(Double(samples[j].free - samples[i].free) / dt)
            }
        }
        guard !slopes.isEmpty else { return nil }
        slopes.sort()
        let m = slopes.count / 2
        return slopes.count % 2 == 1 ? slopes[m] : (slopes[m - 1] + slopes[m]) / 2
    }

    // MARK: notificação antecipada

    /// true se a previsão cruzou `notifyDays` e a última notificação de
    /// previsão tem mais de uma semana. Grava a data ao autorizar.
    static func shouldNotify(_ result: Result, now: Double = Date().timeIntervalSince1970,
                             defaults d: UserDefaults = .standard) -> Bool {
        guard case .filling(let days, _) = result, days < notifyDays else { return false }
        let last = d.double(forKey: Prefs.forecastNotifiedAt)
        guard now - last >= notifyInterval else { return false }
        d.set(now, forKey: Prefs.forecastNotifiedAt)
        return true
    }
}
