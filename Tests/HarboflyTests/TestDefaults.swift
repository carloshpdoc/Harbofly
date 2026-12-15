import Foundation

/// UserDefaults isolado para teste.
///
/// Cada suite vira um arquivo em `~/Library/Preferences` que o sistema não
/// apaga, nem com `removePersistentDomain` (sobra um plist vazio). Com UUID no
/// nome, cada rodada deixava arquivos novos: 353 acumulados até 2026-12-15.
/// Nome fixo por uso = no máximo um arquivo por nome, zerado ao criar e ao
/// limpar. Os testes rodam em série (sem `--parallel`).
enum TestDefaults {
    static func suite(_ name: String) -> String { "app.harbofly.tests.\(name)" }

    static func make(_ name: String) -> UserDefaults {
        let d = UserDefaults(suiteName: suite(name))!
        clear(d, name)
        return d
    }

    /// Limpa pela mesma instância que gravou: por outra, a gravação pendente
    /// dela chega depois e o arquivo fica com o dado do último teste.
    static func clear(_ d: UserDefaults, _ name: String) {
        d.removePersistentDomain(forName: suite(name))
    }
}
