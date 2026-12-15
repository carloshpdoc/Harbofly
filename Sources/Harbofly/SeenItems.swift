import Foundation

/// Selo "Novo" na lista do cleaner: item que não estava lá da última vez que o
/// usuário viu a lista. Guarda só caminhos, só no Mac (UserDefaults), nunca vai
/// para o analytics.
enum SeenItems {
    /// Painel aberto por menos que isso não conta como "viu a lista". O foco
    /// produz sessões-relâmpago (medido no dev bundle em 2026-12-15: 2 s ao abrir
    /// pelo `open`, 1 s antes de o usuário abrir de verdade), e uma delas zerava
    /// os novos antes de alguém olhar.
    static let minViewSeconds: TimeInterval = 3

    /// Fechou o painel: conta como visto só com o cleaner na tela e tempo bastante.
    static func countsAsViewed(seconds: TimeInterval, cleanerVisible: Bool) -> Bool {
        cleanerVisible && seconds >= minViewSeconds
    }

    /// Sem referência gravada (1ª execução): nada é novo, senão tudo seria.
    static func isNew(_ path: String, seen: Set<String>?) -> Bool {
        guard let seen else { return false }
        return !seen.contains(path)
    }

    /// Referência depois de o usuário ver a lista.
    /// - Lista completa: vira a nova referência. O que saiu e voltou (cache
    ///   apagado que se refez) é novo de novo.
    /// - Lista parcial (scan em andamento): só soma, para não marcar como novo
    ///   o que ainda não tinha chegado na tela.
    static func afterViewing(seen: Set<String>?, shown: [String], complete: Bool) -> Set<String> {
        complete ? Set(shown) : (seen ?? []).union(shown)
    }

    static func load(_ d: UserDefaults = .standard) -> Set<String>? {
        (d.array(forKey: Prefs.seenTargetPaths) as? [String]).map(Set.init)
    }

    static func save(_ s: Set<String>, _ d: UserDefaults = .standard) {
        d.set(s.sorted(), forKey: Prefs.seenTargetPaths)
    }
}

extension Notification.Name {
    /// Algum painel ou janela do app ficou (ou deixou de ficar) na frente do
    /// usuário. `userInfo["inUse"]`: Bool. Postado pelo AppDelegate.
    static let harboflyUIInUse = Notification.Name("app.harbofly.uiInUse")
}
