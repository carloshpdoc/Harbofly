import Foundation

/// Sinais de produto: retenção (heartbeat), ativação (1ª limpeza), ajustes,
/// confirmações e resultado das ações. Mesma regra do resto: só nomes de
/// evento, enums, faixas e números.
extension Analytics {

    /// Liga os sinais que dependem do histórico local. Chamado no start().
    static func startProductSignals() {
        let d = UserDefaults.standard
        // Quem já limpou antes desta versão não vira "1ª limpeza" agora.
        if !d.bool(forKey: Prefs.firstCleanupSent), !CleanLog.entries().isEmpty {
            d.set(true, forKey: Prefs.firstCleanupSent)
        }
        NotificationCenter.default.addObserver(forName: CleanLog.didChange, object: nil, queue: .main) { _ in
            firstCleanupIfNeeded()
            heartbeat(human: uiOpenedAt != nil)
        }
        heartbeat(human: false)
    }

    // MARK: retenção

    /// No máximo 2 por dia: o 1º sinal do dia e, se o 1º foi só de fundo, outro
    /// quando a pessoa abre o app. `human` = abriu a interface hoje; `passive` =
    /// a limpeza automática liberou algo hoje. Base de D1/D7/D30 e churn
    /// (ausência), sem contar scan de fundo como uso.
    static func heartbeat(human: Bool, defaults d: UserDefaults = .standard, now: Date = Date()) {
        guard enabled, started else { return }
        guard let state = heartbeatState(human: human, defaults: d, now: now) else { return }
        signal("daily_active", parameters: ["human": state.human ? "1" : "0", "passive": state.passive ? "1" : "0"],
               background: !state.human)
    }

    /// Decide se manda (e com quais flags) e grava o estado. nil = não manda.
    static func heartbeatState(human: Bool, defaults d: UserDefaults, now: Date)
        -> (human: Bool, passive: Bool)? {
        let day = dayIndex(now)
        let sentDay = d.integer(forKey: "hf.analytics.hb.day")
        let sentHuman = d.bool(forKey: "hf.analytics.hb.human")
        if sentDay == day && (sentHuman || !human) { return nil }
        d.set(day, forKey: "hf.analytics.hb.day")
        d.set(human, forKey: "hf.analytics.hb.human")
        let passive = CleanLog.entries(defaults: d).contains {
            $0.source == .auto && dayIndex(Date(timeIntervalSince1970: $0.ts)) == day
        }
        return (human, passive)
    }

    static func dayIndex(_ date: Date) -> Int {
        Int(date.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: date))) / 86_400
    }

    // MARK: ativação

    /// 1ª limpeza de todas (o "aha"), com o tempo desde o 1º launch em faixas.
    static func firstCleanupIfNeeded(defaults d: UserDefaults = .standard) {
        guard enabled, started, !d.bool(forKey: Prefs.firstCleanupSent),
              let first = CleanLog.entries(defaults: d).last else { return }
        d.set(true, forKey: Prefs.firstCleanupSent)
        let since = d.object(forKey: Prefs.firstLaunchTs) as? Double
        signal("first_cleanup", parameters: [
            "trigger": first.source.rawValue,
            "state": since.map { timeBucket(first.ts - $0) } ?? "unknown",
        ], floatValue: Double(first.bytes) / 1_073_741_824)
    }

    /// Faixas de tempo até a ativação.
    static func timeBucket(_ seconds: Double) -> String {
        switch seconds {
        case ..<300: return "lt5m"
        case ..<3_600: return "lt1h"
        case ..<86_400: return "lt1d"
        case ..<(7 * 86_400): return "lt7d"
        default: return "gte7d"
        }
    }

    // MARK: ajustes

    /// Ajuste mudado (rodapé): nome e valor como enum/faixa. Atualiza as
    /// propriedades de usuário pra o retrato dos ajustes não ficar velho.
    static func settingChanged(_ name: String, _ value: String) {
        guard enabled, started else { return }
        userProps = collectUserProperties()
        uiChanged(kind: name, value: value)
    }

    /// Faixa do limiar de aviso de disco (fração) — nunca o valor exato.
    static func percentBucket(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))pct"
    }

    // MARK: permissões e notificações

    /// Resultado do pedido de permissão de notificações.
    static func notificationPermission(granted: Bool) {
        let value = granted ? "granted" : "denied"
        let d = UserDefaults.standard
        let changed = d.string(forKey: Prefs.notifPermission) != value
        d.set(value, forKey: Prefs.notifPermission)
        guard enabled, started, changed else { return }
        userProps = collectUserProperties()
        signal("permission", parameters: ["kind": "notifications", "state": value])
    }

    /// Notificação enviada / aberta. `kind`: disk_low, disk_forecast, autoclean, worktrees.
    static func notification(_ kind: String, _ action: String) {
        guard enabled, started else { return }
        signal("notification", parameters: ["kind": kind, "action": action])
    }

    // MARK: confirmações e resultados

    /// Diálogo de confirmação mostrado ou aceito, por tela. Cancelado =
    /// mostrado − aceito (na análise). Telas: cleaner, duplicates, uninstall,
    /// crossvolume, sims_unavailable, sims, runtimes_unused, runtimes, trash, snapshots.
    static func confirm(_ screen: String, _ action: String) {
        guard enabled, started else { return }
        signal("confirm", parameters: ["name": screen, "action": action])
    }

    /// Resultado de uma ação que antes só registrava o clique.
    static func actionResult(_ name: String, ok: Bool, count: Int = 0, bytes: Int64 = 0) {
        guard enabled, started else { return }
        signal("action_result", parameters: ["name": name, "state": ok ? "ok" : "failed"],
               metrics: ["item_count": Double(count)], floatValue: Double(bytes) / 1_073_741_824)
    }

    // MARK: saúde técnica e atualização

    static func health(_ event: String, _ params: [String: String]) {
        guard enabled, started else { return }
        signal(event, parameters: params.mapValues { String($0.prefix(100)) }, background: true)
    }

    /// Consumo diário (macOS 27+): CPU, escrita em disco, congelamentos.
    static func healthMetrics(version: String, metrics: [String: Double]) {
        guard enabled, started, !metrics.isEmpty else { return }
        signal("app_health", parameters: ["state": String(version.prefix(40))], metrics: metrics, background: true)
    }

    /// Funil do Sparkle. `version` = versão oferecida; `code` = código do erro.
    static func update(_ action: String, version: String?, code: Int? = nil) {
        guard enabled, started else { return }
        var p = ["action": action]
        if let version { p["state"] = String(version.prefix(40)) }
        if let code { p["reason"] = "code_\(code)" }
        signal("update", parameters: p)
    }
}
