import SwiftUI
import AppKit
import Combine
import ServiceManagement
import UserNotifications
import Sparkle

// MARK: - Config

/// Nome de exibição do app. Trocar aqui reflete na UI inteira.
enum AppInfo {
    static let name = "Harbofly"
    /// id da Window scene principal (usado também pra reconhecer a NSWindow).
    /// "main-2": a janela da 2.0 é horizontal. Com o id antigo o macOS reabria
    /// no tamanho guardado da janela vertical (980×832 aqui) em vez do padrão.
    static let mainWindowID = "main-2"
    /// id da janela "Discos". Cena separada porque a principal é `fixedSize()`
    /// em 470pt e uma tabela de milhares de linhas precisa de janela que estica.
    static let volumesWindowID = "volumes"
    // Lê do próprio bundle (setado pelo make-app.sh). "dev" quando roda via `swift run`.
    // Via symlink (ex.: /opt/homebrew/bin/harbofly, criado pelo cask), o Bundle.main
    // aponta pro diretório do symlink e não acha o Info.plist — resolvemos o
    // executável real e derivamos o .app a partir dele.
    private static let bundle: Bundle = {
        if Bundle.main.infoDictionary?["CFBundleShortVersionString"] != nil { return Bundle.main }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let appURL = exe.deletingLastPathComponent()   // MacOS
            .deletingLastPathComponent()               // Contents
            .deletingLastPathComponent()               // Harbofly.app
        return Bundle(url: appURL) ?? Bundle.main
    }()
    static var version: String { bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }
    static var build: String { bundle.infoDictionary?["CFBundleVersion"] as? String ?? "0" }
    /// Bundle id real (resolve o symlink do CLI também).
    static var bundleID: String? { bundle.bundleIdentifier }
}

/// Apoio (tip jar).
enum Support {
    static let pixKey = "1570c17b-7e20-4258-8ad8-f83f15250502"
    static let webURL = "https://ko-fi.com/buildcomcarlos"
}

/// Chaves de preferência (UserDefaults / @AppStorage).
enum Prefs {
    static let deletePermanently = "deletePermanently"
    static let notifyEnabled = "notifyEnabled"
    static let notifyThreshold = "notifyThreshold"
    static let defaultThreshold = 0.10
    /// Projeto sem atividade (git/mtime) há mais que isso = "parado".
    static let staleThresholdDays = 90
    // Auto-clean (opt-in): limpa 🟢 seguros sozinho, sempre pra Lixeira.
    static let autoCleanEnabled = "autoCleanEnabled"
    // "daily" (= fim do dia, default) | "startofday" | "xcode" | "weekly" | "lowdisk"
    static let autoCleanTrigger = "autoCleanTrigger"
    // Escopo do auto-clean, em escada de custo de rebuild:
    // "caches" = só caches de ferramentas (re-baixam sob demanda);
    // "all"    = + artifacts/DerivedData de projetos PARADOS (default);
    // "max"    = + DerivedData de projetos ativos (rebuild na próxima build).
    static let autoCleanScope = "autoCleanScope"
    static let autoCleanLastRun = "autoCleanLastRun"
    /// Piso: só auto-limpa quando houver pelo menos isso a recuperar.
    static let autoCleanMinBytes = "autoCleanMinBytes"
    static let autoCleanMinBytesDefault = 1_000_000_000
    /// Histórico (últimas 10) e resumo da última limpeza automática.
    static let autoCleanHistory = "autoCleanHistory"
    static let autoCleanLastCleanTs = "autoCleanLastCleanTs"
    static let autoCleanLastBytes = "autoCleanLastBytes"
    static let autoCleanLastCount = "autoCleanLastCount"
    // Cadência da doação: quem já apoiou nunca mais é incomodado; quem adia
    // é adiado por intervalos crescentes.
    static let hasSupported = "hasSupported"
    static let donateSnoozeUntil = "donateSnoozeUntil"
    static let donateSnoozeCount = "donateSnoozeCount"
    /// Dias de snooze por vez que o usuário clica "agora não" (crescente).
    static let snoozeDays: [Double] = [7, 30, 90, 180]
    // Analytics (ver Analytics.swift).
    static let firstLaunchSent = "analyticsFirstLaunchSent"
    static let firstScanSent = "analyticsFirstScanSent"
    // Idioma da UI: "system" (default) ou um código suportado — "pt", "en",
    // "es", "fr", "de", "zh" (ver Localization.swift).
    static let language = "language"
    // Total acumulado (bytes) já limpo pelo app, na vida toda.
    static let totalFreedBytes = "totalFreedBytes"
    /// Histórico detalhado de limpezas (ver CleanLog em Stats.swift).
    static let cleanHistory = "cleanHistory"
    /// Snapshots do tamanho da paisagem por categoria (ver SizeLog): base pra
    /// detecção de crescimento ("X apareceu / cresceu +Y desde…").
    static let sizeHistory = "sizeHistory"
    /// Amostras de espaço livre (DiskForecast): [[ts, livre, total]], mais novas primeiro.
    static let freeSpaceHistory = "freeSpaceHistory"
    /// Última notificação da previsão de disco cheio (epoch).
    static let forecastNotifiedAt = "forecastNotifiedAt"
    /// Timestamps dos scans (ver ScanLog): "quando você usa" no resumo do ano.
    static let scanHistory = "scanHistory"
    /// Ano do resumo cujo convite já foi aberto ou dispensado (mostra 1x por ano).
    static let recapPromptYear = "recapPromptYear"
    /// Conta opcional: id deste Mac na conta, ids de limpezas já enviados e o
    /// histórico baixado dos outros Macs (ver Sync.swift).
    static let syncDeviceID = "syncDeviceID"
    static let syncSentIDs = "syncSentIDs"
    static let remoteCleanHistory = "remoteCleanHistory"
    /// Liga a conta antes do lançamento (só pra testar no bundle de dev).
    static let accountEnabled = "accountEnabled"
    /// Versão em execução; apagada ao sair. Sobrou no launch = saída anormal.
    static let runningVersion = "runningVersion"
    /// Silencia o analytics fora do bundle de produção (testes, gravação).
    static let analyticsDisabledForTesting = "analyticsDisabledForTesting"
    /// Tabela de preços de SSD baixada do site (JSON) e quando foi baixada.
    static let ssdPriceFeed = "ssdPriceFeed"
    static let ssdPriceFeedFetchedAt = "ssdPriceFeedFetchedAt"
    /// Analytics de produto: quando foi o 1º launch, se a 1ª limpeza já foi
    /// contada, estado do item de login e da permissão de notificações.
    static let firstLaunchTs = "analyticsFirstLaunchTs"
    static let firstCleanupSent = "analyticsFirstCleanupSent"
    static let loginItemOn = "loginItemOn"
    static let notifPermission = "notifPermission"
    // Oferta proativa de auto-clean: depois de N limpezas manuais, convida a
    // automatizar (mesma cadência de snooze crescente da doação).
    static let manualCleanCount = "manualCleanCount"
    static let autoOfferSnoozeUntil = "autoOfferSnoozeUntil"
    static let autoOfferSnoozeCount = "autoOfferSnoozeCount"
    /// Limpezas manuais antes de oferecer a automação. Era 3, mas os dados
    /// mostraram que a maioria limpa 1-2x e nunca gatilhava a oferta (só 8 de
    /// 22 usuários a viam) — baixado pra 2 pra ampliar a descoberta.
    static let autoOfferThreshold = 2
    /// Mínimo no tier seguro pra mostrar a faixa "liberar X GB com segurança".
    /// Abaixo disso o atalho não vale o espaço na tela.
    static let quickCleanMinBytes: Int64 = 1_000_000_000
    /// Tiers recolhidos na lista do cleaner (chaves `Tier.key` separadas por vírgula).
    static let collapsedTiers = "collapsedTiers"
    /// Caminhos que estavam na lista da última vez que o usuário a viu (selo "Novo").
    static let seenTargetPaths = "seenTargetPaths"
    /// Ordem das seções do cleaner (chaves `Tier.key` separadas por vírgula).
    static let tierOrder = "tierOrder"
    /// Pastas de projeto que o usuário acrescentou e as que tirou da busca
    /// (caminhos). As detectadas sozinhas não são gravadas: ver DevRoots.
    static let projectFoldersAdded = "projectFoldersAdded"
    static let projectFoldersExcluded = "projectFoldersExcluded"
    /// Pastas que o usuário observa na limpeza e as medições delas (WatchedFolders).
    static let watchedFolders = "watchedFolders"
    static let watchedSamples = "watchedSamples"
    /// Worktree "parada" = removível e sem nenhum arquivo tocado há N dias.
    /// Vale pro lembrete e pra remoção automática.
    static let worktreeIdleDays = "worktreeIdleDays"
    static let worktreeIdleDaysDefault = 1
    /// Lembrete de worktrees paradas (ligado por padrão; no máx 1x por semana).
    static let worktreeReminderEnabled = "worktreeReminderEnabled"
    static let worktreeReminderLastTs = "worktreeReminderLastTs"
    static let worktreeReminderInterval = 604_800.0
    /// Só lembra se as paradas somam pelo menos isso (não incomoda por pouco).
    static let worktreeReminderMinBytes: Int64 = 1_000_000_000
    /// Remoção automática de worktrees paradas dentro do auto-clean (opt-in).
    static let autoCleanWorktrees = "autoCleanWorktrees"
}

// MARK: - Model

enum Tier: String {
    case safe = "Seguro (regenera sozinho)"
    case caution = "Cuidado (recria, mas custa)"
    case info = "Informativo (só leitura)"
    /// Pastas que o usuário escolheu observar: só medidas, nunca apagadas.
    case watched = "Observada (só leitura)"

    /// Tier informativo e observadas: mostrados só pra ciência, o app nunca apaga.
    var isReadOnly: Bool { self == .info || self == .watched }

    /// Chave estável (não localizada) pra persistir o estado recolhido.
    var key: String {
        switch self {
        case .safe: return "safe"
        case .caution: return "caution"
        case .info: return "info"
        case .watched: return "watched"
        }
    }
}

/// Ordenação da lista do cleaner (aplicada dentro de cada tier).
enum CleanerSort: CaseIterable { case size, oldest, name }

struct CleanTarget: Identifiable {
    let id = UUID()
    let url: URL
    /// Rótulo fixo (nomes de projeto/pasta). Rows 100% localizadas (Docker)
    /// usam labelKey no lugar.
    var label = ""
    /// Rótulo localizado, resolvido na render — troca junto com o idioma.
    var labelKey: KeyPath<L, String>? = nil
    /// Descrição como referência (não String): resolvida na render pra
    /// acompanhar a troca de idioma sem precisar de re-scan.
    let detailKey: KeyPath<L, String>
    /// Detalhe dinâmico (texto já resolvido) que sobrepõe o detailKey quando
    /// presente — ex.: a nota personalizada do alerta de crescimento. Como já é
    /// string pronta, não re-localiza na troca de idioma (igual os labels de
    /// growth, que também são resolvidos no scan).
    var detailOverride: String? = nil
    let tier: Tier
    var bytes: Int64

    var displayLabel: String { labelKey.map { L10n[keyPath: $0] } ?? label }
    /// Worktree que o app pode remover (🟡): não travada, com branch, sem mudanças.
    var isRemovableWorktree: Bool { isWorktree && tier == .caution && !worktreePrune }
    /// Removível E sem nenhum arquivo tocado há `days` dias (sem medida = não é parada).
    func isIdleWorktree(days: Int, now: Date = Date()) -> Bool {
        guard isRemovableWorktree, let m = lastModified else { return false }
        return now.timeIntervalSince(m) >= Double(days) * 86_400
    }
    var detail: String { detailOverride ?? L10n[keyPath: detailKey] }
    /// Categoria genérica pra histórico e telemetria — NUNCA nome de projeto.
    /// DerivedData do Xcode é por-projeto (pasta "Projeto-hash"), então força
    /// "DerivedData"; o resto usa o nome (genérico) da pasta de cache.
    var category: String {
        if let categoryOverride { return categoryOverride }
        if isDocker { return "Docker" }
        if isGitGC { return "git" }
        // O nome da pasta de uma worktree costuma ser o da branch: nunca vai pra telemetria.
        if isWorktree { return "worktree" }
        if url.path.contains("/Xcode/DerivedData/") { return "DerivedData" }
        if AppUpdaterCache.matches(url.lastPathComponent) { return "AppUpdater" }
        return url.lastPathComponent
    }
    /// Dias desde a última atividade do projeto dono (só artifacts de dev;
    /// nil quando não se aplica ou não deu pra medir).
    var staleDays: Int? = nil
    /// mtime do arquivo mais recente dentro do alvo = "quando foi tocado pela
    /// última vez". Sinal direto de quão velho/abandonado é o cache/artifact.
    var lastModified: Date? = nil
    /// Projeto parado com mudanças não commitadas ou commits não pushados —
    /// trabalho esquecido sem backup no remoto (só checado quando parado).
    var unsavedWork = false
    /// Alvo do Docker: a ação é `docker system prune` (irreversível), não Lixeira.
    var isDocker = false
    /// Alvo de `git gc`: a ação é recompactar o histórico do repo (seguro, não
    /// perde commits), não Lixeira. `url` é a pasta do projeto (pra rodar `git -C`).
    /// `bytes` é a estimativa de recuperável; o liberado real é medido no gc.
    var isGitGC = false
    /// Worktree git ligada a um repo (`git worktree add`): só informa, o app não
    /// apaga — remover é `git worktree remove`, que recusa se houver mudanças.
    var isWorktree = false
    /// Repo principal da worktree (onde roda `git -C <repo> worktree …`).
    var worktreeRepo: URL? = nil
    /// Branch da worktree (pro comando de desfazer: `git worktree add <pasta> <branch>`).
    var worktreeBranch: String? = nil
    /// Commits da worktree que não estão em nenhum remote (nil = não medido).
    /// Remover a worktree não os perde: a branch fica no repo.
    var worktreeLocalCommits: Int? = nil
    /// Linha de registros órfãos (pasta já apagada): a ação é `git worktree prune`.
    var worktreePrune = false
    /// O que impede a remoção, já em texto (ex.: "Arquivo novo: .probe/ (+2)").
    var worktreePending: String? = nil
    /// Selo de crescimento no próprio item ("📈 Cresceu +8 GB em 16 dias"), em
    /// vez de uma linha separada pra mesma pasta.
    var growthNote: String? = nil
    /// Linha do purgeable quando há snapshots locais do Time Machine: habilita o
    /// botão de thinning (recupera o espaço que o macOS só liberaria sob pressão).
    var canThinSnapshots = false
    /// Categoria fixa pra histórico/telemetria quando o nome da pasta não serve
    /// (ex.: versões "2.1.325" do Claude Code viram "ClaudeCode").
    var categoryOverride: String? = nil
    /// Sobra em pasta temporária (`TempFiles`): na hora de apagar, confere de
    /// novo que continua parada.
    var isTemp = false
    /// Build artifact dentro de um projeto (scanner de desenvolvimento, em
    /// qualquer DevRoot): o auto-clean só leva de projeto parado.
    var isProjectArtifact = false
    /// Pasta grande ignorada pelo git dentro de um projeto, que não é build
    /// conhecido (saída de script, download, dado): só informa.
    var isGitIgnored = false

    /// Chave para tirar repetidos: a pasta observada é outra linha, mesmo
    /// quando a limpeza já lista o mesmo caminho em outra seção.
    var dedupeKey: String { tier == .watched ? "watched:" + url.path : url.path }
}

func fmt(_ bytes: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    return f.string(fromByteCount: bytes)
}

/// Idade relativa ("há 3 meses" / "3 months ago") no idioma corrente do app.
/// Compartilhado pelo cleaner (idade dos caches) e pela aba Apps (última vez aberto).
func relativeAge(_ date: Date) -> String {
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .full
    let id: String
    switch Lang.current {
    case .pt: id = "pt_BR"
    case .en: id = "en"
    case .es: id = "es"
    case .fr: id = "fr"
    case .de: id = "de"
    case .zh: id = "zh_Hans"
    case .ko: id = "ko"
    }
    f.locale = Locale(identifier: id)
    return f.localizedString(for: date, relativeTo: Date())
}

/// Um simulador individual do CoreSimulator (pra deleção seletiva na UI).
struct SimDevice: Identifiable {
    let id: String        // UDID
    let name: String      // "iPhone 15"
    let runtime: String   // "iOS 17.2"
    let bytes: Int64
    let booted: Bool
}

/// Um runtime de simulador (imagem de disco do iOS/watchOS…). Fica FORA de
/// ~/Library/Developer/CoreSimulator, então não entra no tamanho daquela linha.
struct SimRuntime: Identifiable {
    let id: String          // identificador da imagem (o que `simctl runtime delete` recebe)
    let name: String        // "iOS 27.2" ou "iOS 27.2 (iPhone19,4)" pra variante de hardware
    let bytes: Int64
    let lastUsed: Date?     // nil = nunca usado
    let deletable: Bool     // o simctl diz se dá pra apagar (os que vêm com o Xcode, não)
    let deviceCount: Int    // simuladores que dependem dele (ficam inutilizáveis se apagar)
    let inUse: Bool         // algum simulador dele está ligado agora
}

// MARK: - Scanner

/// Caixa de resultado pro `bounded(_:_:)` transferir o valor da thread de
/// trabalho pra chamadora (leitura só após a barreira do semáforo).
private final class ResultBox<T> { var value: T?; init() {} }

/// Tempo de cada scanner do scan corrente, pra saber onde um scan lento gasta.
/// Os scanners rodam em paralelo e o watchdog/progresso lê da main, por isso o
/// lock. Os nomes são fixos (ids dos scanners), nunca caminho.
final class ScanTimings: @unchecked Sendable {   // todo estado passa pelo lock
    private let lock = NSLock()
    private var running: [String: Date] = [:]
    private var done: [(name: String, ms: Int)] = []
    private var timeouts = 0
    private var timedOutNames: [String] = []
    private var expected = 0

    func reset() { lock.lock(); running = [:]; done = []; timeouts = 0; timedOutNames = []; expected = 0; lock.unlock() }
    /// Nº de scanners que o scan vai rodar (denominador do progresso).
    func expect(_ n: Int) { lock.lock(); expected = max(0, n); lock.unlock() }
    func begin(_ name: String, at date: Date = Date()) { lock.lock(); running[name] = date; lock.unlock() }
    func end(_ name: String, ms: Int, timedOut: Bool) {
        lock.lock()
        done.append((name, ms))
        if timedOut { timeouts += 1; timedOutNames.append(name) }
        running[name] = nil
        lock.unlock()
    }
    /// Scanner rodando há mais tempo agora ("" se nenhum está rodando).
    var stage: String {
        lock.lock(); defer { lock.unlock() }
        return running.min { $0.value != $1.value ? $0.value < $1.value : $0.key < $1.key }?.key ?? ""
    }
    /// Um scanner rodando há mais de `seconds` (o mais antigo), ou nil. É o sinal
    /// de enumerador travado: lento-mas-andando não dispara.
    func stalled(after seconds: TimeInterval, now: Date = Date()) -> String? {
        lock.lock(); defer { lock.unlock() }
        return running.filter { now.timeIntervalSince($0.value) > seconds }
            .min { $0.value != $1.value ? $0.value < $1.value : $0.key < $1.key }?.key
    }
    /// Etapas concluídas e o total esperado, pro progresso na UI.
    var progress: (done: Int, total: Int) {
        lock.lock(); defer { lock.unlock() }
        return (done.count, max(expected, done.count))
    }
    var boundedTimeouts: Int { lock.lock(); defer { lock.unlock() }; return timeouts }
    /// Etapas abandonadas por estourar o teto, na ordem em que estouraram.
    var timedOut: [String] { lock.lock(); defer { lock.unlock() }; return timedOutNames }
    func slowest(_ n: Int) -> [(name: String, ms: Int)] {
        lock.lock(); defer { lock.unlock() }
        return Self.slowest(done, n)
    }
    /// Os `n` mais lentos, do maior pro menor (empate: ordem de término).
    static func slowest(_ timings: [(name: String, ms: Int)], _ n: Int) -> [(name: String, ms: Int)] {
        Array(timings.enumerated()
            .sorted { $0.element.ms != $1.element.ms ? $0.element.ms > $1.element.ms : $0.offset < $1.offset }
            .prefix(max(0, n)).map(\.element))
    }
}

/// Resultado de cada scanner por índice, escrito pelos workers do collectAll.
private final class ScanResults: @unchecked Sendable {   // todo estado passa pelo lock
    private let lock = NSLock()
    private var slots: [[CleanTarget]]
    init(count: Int) { slots = Array(repeating: [], count: count) }
    func set(_ i: Int, _ r: [CleanTarget]) { lock.lock(); slots[i] = r; lock.unlock() }
    var all: [CleanTarget] { lock.lock(); defer { lock.unlock() }; return slots.flatMap { $0 } }
}

/// Um resultado por índice, escrito de threads paralelas (concurrentPerform) e
/// lido depois de todas terminarem, ou entregue à main thread.
final class Slots<T>: @unchecked Sendable {   // todo estado passa pelo lock
    private let lock = NSLock()
    private var values: [T?]
    init(count: Int) { values = Array(repeating: nil, count: count) }
    func set(_ i: Int, _ v: T?) { lock.lock(); values[i] = v; lock.unlock() }
    func get(_ i: Int) -> T? { lock.lock(); defer { lock.unlock() }; return values[i] }
    var all: [T] { lock.lock(); defer { lock.unlock() }; return values.compactMap { $0 } }
}

/// Roda `/usr/bin/git` e devolve o stdout (nil se o git faltar ou falhar).
/// Local, sem rede. Função livre (sem `self`) pra ser chamada também de dentro
/// do closure `[weak self]` do delete().
private func runGit(_ args: [String]) -> String? {
    let gitPath = "/usr/bin/git"
    guard FileManager.default.isExecutableFile(atPath: gitPath) else { return nil }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: gitPath)
    p.arguments = args
    let out = Pipe()
    p.standardOutput = out
    p.standardError = Pipe()
    do { try p.run() } catch { return nil }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { return nil }
    return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Como `runGit`, mas devolve também o stderr: pra mostrar ao usuário o motivo
/// exato quando o git recusa algo (ex.: `worktree remove` numa worktree com mudanças).
private func runGitResult(_ args: [String]) -> (ok: Bool, out: String, err: String) {
    let gitPath = "/usr/bin/git"
    guard FileManager.default.isExecutableFile(atPath: gitPath) else { return (false, "", "git not found") }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: gitPath)
    p.arguments = args
    let out = Pipe(), err = Pipe()
    p.standardOutput = out
    p.standardError = err
    do { try p.run() } catch { return (false, "", error.localizedDescription) }
    let o = out.fileHandleForReading.readDataToEndOfFile()
    let e = err.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    func str(_ d: Data) -> String {
        (String(data: d, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return (p.terminationStatus == 0, str(o), str(e))
}

/// Aspas simples de shell (o comando de desfazer é colado no Terminal).
func shellQuote(_ s: String) -> String {
    "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// Tamanhos do object store do repo (em BYTES), via `git count-objects -v` —
/// barato (lê metadados do .git, sem varrer arquivo por arquivo).
/// `loose` = objetos soltos, `pack` = packs, `garbage` = lixo.
/// Recuperável por `git gc` ≈ loose + garbage; total em disco ≈ loose+pack+garbage.
private func gitCountObjects(_ repo: URL) -> (loose: Int64, pack: Int64, garbage: Int64) {
    guard let out = runGit(["-C", repo.path, "count-objects", "-v"]) else { return (0, 0, 0) }
    var loose: Int64 = 0, pack: Int64 = 0, garbage: Int64 = 0
    for line in out.split(whereSeparator: \.isNewline) {
        let parts = line.split(separator: ":", maxSplits: 1)
        guard parts.count == 2 else { continue }
        let key = parts[0].trimmingCharacters(in: .whitespaces)
        let kb = Int64(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0
        switch key {
        case "size": loose = kb * 1024
        case "size-pack": pack = kb * 1024
        case "size-garbage": garbage = kb * 1024
        default: break
        }
    }
    return (loose, pack, garbage)
}

final class DiskScanner: ObservableObject {
    /// Watchdog do scan: se UMA etapa passar desse tempo rodando (enumerador
    /// travado no kernel), finaliza com o parcial e libera a UI. Mede a etapa, não
    /// o total: scan lento mas andando (disco frio, home grande) não é cortado.
    /// É backstop — o teto por-scanner (folderScanTimeout) já contém o caso comum.
    private static let scanStageStallSeconds: TimeInterval = 60
    /// Intervalo do watchdog e da atualização do progresso na UI.
    private static let scanPollSeconds: TimeInterval = 1
    /// Quantos scanners rodam ao mesmo tempo. São I/O de disco: paralelo corta o
    /// tempo total pra perto da etapa mais lenta sem saturar o SSD.
    static let scanParallelism = 6
    /// Teto por scanner de pasta suscetível a wedge (Containers/Application
    /// Support/pastas do usuário). Estourou = abandona aquele scanner e segue.
    private static let folderScanTimeout: TimeInterval = 8
    /// Teto das mesmas etapas no CLI: mais folgado (sem UI esperando), mas
    /// existe. Medido em 2026-12-11: sem teto, `harbofly scan` ficou parado
    /// 10+ min em getattrlistbulk numa pasta do iCloud só na nuvem
    /// (~/Documents/huggingface). Quem roda o CLI agendado (skill de agente)
    /// ficaria preso pra sempre.
    static let cliFolderScanTimeout: TimeInterval = 60
    /// Nº de limpezas passadas de uma categoria pra considerá-la "hábito" do
    /// usuário (habilita a nota personalizada no alerta de crescimento).
    private static let familiarThreshold = 2
    /// Incrementado a cada scan(); identifica o scan corrente pro watchdog e pro
    /// streaming não cruzarem resultados de varreduras diferentes.
    private(set) var scanGeneration = 0

    /// Roda `work` numa thread separada e devolve nil se estourar `timeout`. Pro
    /// sizing de pastas que podem travar pra sempre no kernel (getattrlistbulk
    /// preso num file-provider órfão): a thread abandonada fica parada até o
    /// syscall retornar (ou nunca), mas o scan não trava junto. Raro e contido.
    private func bounded<T>(_ timeout: TimeInterval, _ work: @escaping () -> T) -> T? {
        let box = ResultBox<T>()
        let sem = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            box.value = work()
            sem.signal()
        }
        // Só lê box.value no caminho de sucesso (barreira do semáforo garante o
        // happens-before); no timeout, ignora — a escrita tardia fica sem leitor.
        return sem.wait(timeout: .now() + timeout) == .success ? box.value : nil
    }

    @Published var targets: [CleanTarget] = []
    @Published var scanning = false
    /// Pasta observada acrescentada durante um scan: o scan leu a lista antes,
    /// então as observadas são medidas de novo quando ele termina.
    private var watchedDirty = false

    /// Tira as observadas que o usuário removeu enquanto a medição rodava.
    static func stillWatched(_ targets: [CleanTarget], paths: [String]) -> [CleanTarget] {
        targets.filter { $0.tier != .watched || paths.contains($0.url.path) }
    }

    /// Mede só as pastas observadas e troca as linhas delas na lista.
    func refreshWatched() {
        // scanProgress sem scanning = o watchdog liberou a tela, mas o scan antigo
        // ainda vai trocar a lista inteira quando terminar.
        if scanning || scanProgress != nil { watchedDirty = true }
        guard !scanning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let box = Slots<[CleanTarget]>(count: 1)
            box.set(0, self.scanWatched())
            DispatchQueue.main.async {
                guard !self.scanning else { self.watchedDirty = true; return }
                self.targets.removeAll { $0.tier == .watched }
                self.targets += Self.stillWatched(box.get(0) ?? [], paths: WatchedFolders.paths())
                self.targets.sort { $0.bytes > $1.bytes }
            }
        }
    }
    /// Etapas concluídas/total do scan em andamento; nil quando não há scan.
    /// Continua visível se o watchdog liberou a UI e uma etapa lenta ainda roda.
    @Published var scanProgress: (done: Int, total: Int)?
    @Published var freeBytes: Int64 = 0
    /// Previsão de disco cheio (DiskForecast), só com amostras locais.
    @Published var forecast: DiskForecast.Result = .collecting(daysLeft: Int(DiskForecast.minSpanDays))
    @Published var totalBytes: Int64 = 0
    @Published var lastScan: Date?
    @Published var lastFreedBytes: Int64 = 0
    @Published var lastDeletePermanent = false
    /// Bytes de temporários que foram pra Lixeira numa limpeza no modo permanente.
    @Published var lastTempTrashedBytes: Int64 = 0
    @Published var justCleaned = false
    /// Comandos `git worktree add` pra desfazer a última remoção de worktrees
    /// (mostrados numa faixa até o usuário fechar).
    @Published var worktreeUndo: [String] = []
    @Published var deleting = false
    @Published var deletingDone = 0
    @Published var deletingTotal = 0
    /// Resultado da última tentativa de apagar simuladores indisponíveis:
    /// nil = não rodou; 0 = nenhum encontrado; N = quantos foram apagados.
    @Published var simDeleteDone: Int?
    /// Runtimes de simulador não usados apagados no último clique (nil = não rodou).
    @Published var runtimeDeleteDone: Int?
    /// Simuladores disponíveis (nome, runtime, tamanho) pra deleção seletiva na UI.
    @Published var simulators: [SimDevice] = []
    /// Nº de simuladores apagados na última deleção seletiva (nil = não rodou).
    @Published var simSpecificDeleteDone: Int?
    /// Runtimes de simulador (imagens), pra deleção seletiva na UI.
    @Published var simRuntimes: [SimRuntime] = []
    /// Resultado da última deleção seletiva de runtimes (nil = não rodou).
    @Published var runtimeSpecificDeleteDone: (ok: Int, failed: Int, reason: String?)?
    /// Bytes liberados no último "esvaziar Lixeira" (nil = não rodou).
    @Published var trashEmptiedBytes: Int64?
    /// Nº de alertas de crescimento no último scan — badge do vigia no menu-bar.
    @Published var growthCount = 0
    /// Caminhos da lista na última vez que o usuário a viu (selo "Novo").
    /// nil = ainda sem referência: nada aparece como novo.
    @Published private(set) var seenPaths: Set<String>? = SeenItems.load()
    /// A aba do cleaner está na tela (a view atualiza ao abrir e ao trocar de aba).
    var cleanerVisible = false
    /// Último estado de uso recebido do AppDelegate (pra pegar a transição).
    private var uiInUse = false
    private var uiOpenedAt: Date?
    private var uiInUseObserver: AnyCancellable?

    /// Evita disparar a notificação de disco baixo repetidamente: só notifica
    /// quando o espaço livre CRUZA pra baixo do limite.
    private var wasBelowThreshold = false

    private let home = FileManager.default.homeDirectoryForCurrentUser
    private let minBytes: Int64 = 10_000_000 // ignora ruído < 10 MB

    /// Telemetria de "paisagem" (ecossistemas + caches não reconhecidos): 1x
    /// por execução do app, pra não repetir o sizing pesado a cada scan.
    private var landscapeReported = false

    /// true = ao final do scan corrente, roda a limpeza automática.
    private var pendingAutoClean = false
    private var autoCleanTimer: Timer?
    /// Refresh leve do espaço livre pro % do menu-bar (statfs, sem scan).
    private var diskTimer: Timer?

    /// `autoTriggers: false` = modo CLI: sem observers, timers ou notificações.
    init(autoTriggers: Bool = true) {
        guard autoTriggers else { return }
        // Os triggers do auto-clean vivem aqui (a UI do popover pode nem ter
        // sido criada ainda; o scanner existe desde o launch).
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.apple.dt.Xcode" else { return }
            self?.autoCleanIfDue(fromXcodeQuit: true)
        }
        // Fechou o painel com o cleaner na tela: o que estava na lista foi visto.
        uiInUseObserver = NotificationCenter.default.publisher(for: .harboflyUIInUse)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self, let inUse = note.userInfo?["inUse"] as? Bool else { return }
                if inUse && !self.uiInUse { self.uiOpenedAt = Date() }
                if self.uiInUse && !inUse {
                    let seconds = self.uiOpenedAt.map { Date().timeIntervalSince($0) } ?? 0
                    if SeenItems.countsAsViewed(seconds: seconds, cleanerVisible: self.cleanerVisible) {
                        self.markListSeen()
                    }
                }
                self.uiInUse = inUse
            }
        autoCleanTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            self?.autoCleanIfDue(fromXcodeQuit: false)
            self?.worktreeReminderIfDue()
        }
        // Checagem inicial (ex.: agendamento semanal vencido com o Mac desligado),
        // com folga pra não competir com o scan de abertura.
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self] in
            self?.autoCleanIfDue(fromXcodeQuit: false)
        }
        // % do menu-bar vivo sem pagar scan: statfs a cada 3 min é barato.
        diskTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { [weak self] _ in
            self?.refreshDiskSpace()
        }
        refreshDiskSpace()
    }

    /// Atualiza só free/total (statfs) sem escanear — barato, pro vigia do menu-bar.
    func refreshDiskSpace() {
        let (free, total) = diskSpace()
        freeBytes = free
        totalBytes = total
        updateForecast()
    }

    /// Grava a amostra (máx 1 a cada 6 h), recalcula a previsão e avisa com
    /// antecedência se o disco vai chegar ao limite do alerta em poucos dias.
    private func updateForecast() {
        guard totalBytes > 0 else { return }
        DiskForecast.record(free: freeBytes, total: totalBytes)
        forecast = DiskForecast.forecast(DiskForecast.samples(), threshold: notifyThreshold)
        guard notifyEnabled, DiskForecast.shouldNotify(forecast) else { return }
        guard case .filling(let days, let perWeek) = forecast else { return }
        let content = UNMutableNotificationContent()
        content.title = L10n.forecastNotifTitle
        content.body = L10n.forecastNotifBody(days: days, perWeek: fmt(perWeek))
        let req = UNNotificationRequest(identifier: DiskForecast.notificationID, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
        Analytics.notification("disk_forecast", "sent")
    }

    /// Por que o scan rodou (analytics): open, timer, button, autoclean,
    /// reminder, post_action. Só o scan de fundo é rarefeito no envio.
    private var currentScanTrigger = "other"

    /// Tick do watchdog/progresso: roda até o scan `gen` terminar (scanProgress
    /// vira nil) ou outro começar.
    private func watchScan(gen: Int, timings: ScanTimings) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.scanPollSeconds) { [weak self] in
            guard let self = self, self.scanGeneration == gen, self.scanProgress != nil else { return }
            let p = timings.progress
            if p.total > 0 { self.scanProgress = p }
            if self.scanning, let stuck = timings.stalled(after: Self.scanStageStallSeconds) {
                Analytics.failure("scan", reason: "watchdog", count: self.targets.count, stage: stuck)
                self.scanning = false
                self.lastScan = Date()
            }
            self.watchScan(gen: gen, timings: timings)
        }
    }

    func scan(trigger: String = "post_action") {
        // Não escanear no meio de uma limpeza: o rescan final do delete() reconcilia.
        guard !scanning, !deleting else { return }
        scanning = true
        currentScanTrigger = trigger
        scanGeneration &+= 1
        let gen = scanGeneration
        let startedAt = Date()
        // Próprio de cada scan: o watchdog libera a UI e um scan novo pode
        // começar enquanto este ainda roda, então nada de estado compartilhado.
        let timings = ScanTimings()
        // Zera a lista já: o streaming abaixo repopula progressivamente. Sem isso,
        // o resultado do scan anterior fica visível misturado com os itens novos.
        targets = []
        scanProgress = (0, 0)
        // Watchdog: um único enumerador do sistema pode travar pra sempre no
        // kernel (getattrlistbulk preso num file-provider órfão / iCloud dataless
        // / mount de rede morto). Sem isso o spinner rodava infinito ("escaneando
        // sem parar"). Se uma etapa passar do teto, finaliza com o que já apareceu
        // no streaming e libera a UI. gen evita que um watchdog velho mate um scan
        // novo. O mesmo tick publica o progresso.
        watchScan(gen: gen, timings: timings)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let (free, total) = self.diskSpace()
            // Streaming: cada scanner que termina já joga seus itens na tela
            // (ordenados por tamanho), pro usuário ver os grandes recuperáveis em
            // segundos em vez de esperar a varredura inteira num disco cheio.
            let found = self.collectAll(timings: timings) { batch in
                DispatchQueue.main.async {
                    guard self.scanGeneration == gen else { return }   // rescan/limpeza começou outro
                    var seen = Set(self.targets.map(\.dedupeKey))
                    self.targets += Self.stillWatched(batch, paths: WatchedFolders.paths())
                        .filter { seen.insert($0.dedupeKey).inserted }
                    self.targets.sort { $0.bytes > $1.bytes }
                    if self.freeBytes == 0 { self.freeBytes = free; self.totalBytes = total }
                }
            }
            // Detecção de crescimento: diffa a paisagem atual contra o snapshot
            // e grava o novo. Fora do collectAll pra não pesar no modo CLI.
            let growth = self.growthAlerts(from: found)
            // Telemetria de "paisagem". Docker é por scan (barato,
            // já probado); ecossistemas + caches não reconhecidos rodam 1x por
            // execução do app pra não pagar o sizing de ~/Library/Caches todo scan.
            if Analytics.enabled {
                Analytics.dockerState(self.lastDockerState)
                if !self.landscapeReported {
                    self.landscapeReported = true
                    Analytics.ecosystems(self.detectedEcosystems())
                    let unrec = self.unrecognizedCacheDirs()
                    Analytics.cacheUnrecognized(count: unrec.count,
                                                totalBytes: unrec.reduce(0) { $0 + $1.bytes })
                    Analytics.cacheUnrecognizedItems(unrec.map { ($0.url.lastPathComponent, $0.bytes) })
                }
            }
            DispatchQueue.main.async {
                // Se um novo scan já começou (gen mudou), descarta este resultado.
                // Se só o watchdog disparou (scanning já false, mesmo gen), ainda
                // reconcilia pro resultado completo — o scan terminou, só demorou.
                guard self.scanGeneration == gen else { return }
                self.scanProgress = nil
                self.freeBytes = free
                self.totalBytes = total
                var merged = found
                for i in merged.indices {
                    // A observada tem o selo próprio (variação da semana).
                    if merged[i].tier != .watched, let note = growth.notes[merged[i].url.path] {
                        merged[i].growthNote = note
                    }
                }
                self.targets = growth.standalone + Self.stillWatched(merged, paths: WatchedFolders.paths())
                self.growthCount = growth.standalone.count + growth.notes.count
                self.lastScan = Date()
                self.scanning = false
                if self.watchedDirty { self.watchedDirty = false; self.refreshWatched() }
                self.checkLowSpaceNotification()
                self.checkWorktreeReminder()
                let ms = Int(Date().timeIntervalSince(startedAt) * 1000)
                let cleanable = found.filter { !$0.tier.isReadOnly }
                let recoverable = cleanable.reduce(Int64(0)) { $0 + $1.bytes }
                // Composição só do que é recuperável (o tier informativo fica de
                // fora — inclui a linha "purgeable" cujo path é a home).
                var byCategory: [String: Int64] = [:]
                for t in cleanable { byCategory[t.category, default: 0] += t.bytes }
                let freeRatio = total > 0 ? Double(free) / Double(total) : 1
                Analytics.scanFinished(durationMs: ms, itemCount: found.count,
                                       recoverableBytes: recoverable,
                                       freeRatio: freeRatio, byCategory: byCategory,
                                       growthBadges: growth.notes.count,
                                       growthAggregates: growth.standalone.count,
                                       trigger: self.currentScanTrigger,
                                       slowest: timings.slowest(2),
                                       boundedTimeouts: timings.boundedTimeouts)
                self.reportWorktreeLandscape()
                self.reportUIPrefs()
                if self.pendingAutoClean {
                    self.pendingAutoClean = false
                    self.performAutoClean()
                }
            }
        }
    }

    /// Entrou na lista desde a última vez que o usuário a viu.
    func isNew(_ t: CleanTarget) -> Bool { SeenItems.isNew(t.url.path, seen: seenPaths) }

    /// O usuário viu a lista: o que está nela deixa de ser novo.
    func markListSeen() {
        let complete = !scanning && scanProgress == nil
        let s = SeenItems.afterViewing(seen: seenPaths, shown: targets.map(\.url.path), complete: complete)
        seenPaths = s
        SeenItems.save(s)
    }

    /// Só estes itens deixam de ser novos (ex.: recolheu o grupo deles).
    func markSeen(_ items: [CleanTarget]) {
        // Sem referência nada é novo; criar uma só com estes itens marcaria o resto.
        guard seenPaths != nil else { return }
        let s = SeenItems.afterViewing(seen: seenPaths, shown: items.map(\.url.path), complete: false)
        seenPaths = s
        SeenItems.save(s)
    }

    /// Descarta o resultado de um scan ainda rodando (ex.: o watchdog liberou a
    /// UI e o usuário limpou). Sem isso a reconciliação atrasada repunha na lista
    /// os itens recém-apagados, com o tamanho antigo. Devolve true se abandonou:
    /// o delete() reescaneia no fim, pra lista não ficar parcial sem aviso.
    /// Um auto-clean que esperava esse scan é cancelado (não migra pra outro
    /// scan qualquer); o timer volta a tentar, porque autoCleanLastRun não mudou.
    @discardableResult
    func abandonInFlightScan() -> Bool {
        guard scanning || scanProgress != nil else { return false }
        scanGeneration &+= 1
        scanning = false
        scanProgress = nil
        pendingAutoClean = false
        return true
    }

    /// Apaga os itens. `permanently == false` (default) move pra Lixeira
    /// (recuperável, mas o espaço só é liberado ao esvaziar a Lixeira);
    /// `true` remove de vez, liberando o espaço na hora.
    /// Itens read-only (tier informativo) são ignorados por segurança.
    /// `source` vai pro histórico (CleanLog) e pro analytics de worktrees.
    func delete(_ items: [CleanTarget], permanently: Bool, source: CleanSource = .manual) {
        // A pasta que está sendo hibernada agora não entra: o zip ainda não foi
        // conferido, e limpar no meio deixaria a hibernação sem original.
        let hibernating = HibernationManager.shared.busyPath
        let deletable = items.filter { !$0.tier.isReadOnly && $0.url.path != hibernating }
        guard !deletable.isEmpty else { return }
        let rescanAfter = abandonInFlightScan()
        deleting = true
        deletingDone = 0
        deletingTotal = deletable.count
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var freed: Int64 = 0
            var count = 0
            var anyFailed = false
            var firstReason: String? = nil
            var firstFailedCategory: String? = nil   // categoria genérica (DerivedData, node_modules…)
            // Bytes liberados por tipo genérico de cache (nunca o caminho/nome real).
            var byCategory: [String: Int64] = [:]
            // Comandos pra trazer de volta as worktrees removidas (a branch fica no repo).
            var undo: [String] = []
            // Analytics de worktrees: resultado por motivo genérico (nunca o texto do git).
            var wtOK = 0, wtLocked = 0, wtDirty = 0, wtOther = 0, wtPruned = 0
            var wtFreed: Int64 = 0
            var tempTrashedBytes: Int64 = 0   // temporário sempre vai pra Lixeira, mesmo no modo permanente
            let excludedFolders = DevRoots.excludedPaths(.standard)
            let watched = WatchedFolders.paths()   // lidas agora, não no scan
            for item in deletable {
                var ok = false
                var gone = false      // path já não existe: benigno, não é falha
                var itemFreed = item.bytes   // gitGC sobrescreve com o liberado medido
                var refusal: String? = nil   // motivo que o git deu ao recusar (worktree)
                var rowNote: String? = nil   // motivo da recusa, já em texto, pra mostrar na linha
                if WatchedFolders.blocksDelete(item, watched: watched) {
                    rowNote = L10n.watchedProtected
                    if firstReason == nil { firstReason = "watched"; firstFailedCategory = item.category }
                } else if item.isDocker {
                    // Docker não vai pra Lixeira: sempre prune (irreversível),
                    // independente do toggle permanente/Lixeira.
                    ok = DockerEngine.prune()
                    if !ok, firstReason == nil { firstReason = "other" }
                } else if item.isGitGC {
                    // `git gc` recompacta o histórico (seguro — não perde commits);
                    // libera espaço de verdade no disco (não é Lixeira). Mede o
                    // antes/depois pelo próprio git pra reportar o liberado real.
                    let before = gitCountObjects(item.url)
                    ok = runGit(["-C", item.url.path, "gc"]) != nil
                    if ok {
                        let after = gitCountObjects(item.url)
                        let delta = (before.loose + before.pack + before.garbage)
                                  - (after.loose + after.pack + after.garbage)
                        itemFreed = max(0, delta)
                    } else if firstReason == nil { firstReason = "other" }
                } else if item.isWorktree, let repo = item.worktreeRepo {
                    // Worktree não vai pra Lixeira: quem remove é o git, SEM --force.
                    // Ele mesmo recusa, na hora da remoção, worktree travada ou com
                    // qualquer mudança/arquivo novo — sem janela de corrida com o scan.
                    if item.worktreePrune {
                        // Só registros cuja pasta já sumiu: limpa metadado, 0 byte.
                        let r = runGitResult(["-C", repo.path, "worktree", "prune"])
                        ok = r.ok
                        itemFreed = 0
                        if !ok { refusal = r.err }
                    } else if let data = Self.ignoredDataPending(item.url) {
                        // O git remove arquivo ignorado sem avisar e sem Lixeira: mede de novo agora.
                        refusal = data
                    } else {
                        let r = runGitResult(["-C", repo.path, "worktree", "remove", item.url.path])
                        // Prova é a pasta ter sumido, não só o exit code.
                        if r.ok && !FileManager.default.fileExists(atPath: item.url.path) {
                            ok = true
                            if let branch = item.worktreeBranch {
                                undo.append("git -C \(shellQuote(repo.path)) worktree add "
                                            + "\(shellQuote(item.url.path)) \(shellQuote(branch))")
                            }
                        } else {
                            refusal = r.ok ? L10n.worktreeStillThere : r.err
                        }
                    }
                    if !ok, firstReason == nil { firstReason = "other" }
                    if item.worktreePrune {
                        if ok { wtPruned += 1 } else { wtOther += 1 }
                    } else if ok {
                        wtOK += 1
                        wtFreed += itemFreed
                    } else {
                        let r = (refusal ?? "").lowercased()
                        if r.contains("locked") { wtLocked += 1 }
                        else if r.contains("modified") || r.contains("untracked") { wtDirty += 1 }
                        else { wtOther += 1 }
                    }
                } else if item.isTemp,
                          // Arquivos abertos medidos para este item, depois do passeio dele (~0,5 s):
                          // medidos uma vez pro lote, um programa podia abrir a pasta no meio.
                          let tempRefusal = TempFiles.refusal(item.url, tier: item.tier, open: TempFiles.openPaths()) {
                    if tempRefusal == .gone {
                        gone = true
                    } else {
                        // Voltou a ser usada (ou há arquivo aberto) entre o scan e o clique: não mexe.
                        rowNote = L10n.tempBusy
                        if firstReason == nil { firstReason = "busy"; firstFailedCategory = item.category }
                    }
                } else if item.isProjectArtifact, DevRoots.isUnderExcluded(item.url.path, excludedFolders) {
                    // Pasta tirada da busca depois do scan: sai da lista sem apagar.
                    gone = true
                } else if item.category == "AppUpdater",
                          item.url.lastPathComponent.hasSuffix(AppUpdaterCache.shipItSuffix),
                          AppUpdaterCache.shipItRunning() {
                    // Um app está aplicando atualização agora: não mexe na pasta
                    // do ShipIt (o scan pode ter sido antes de ele começar).
                    if firstReason == nil { firstReason = "busy"; firstFailedCategory = item.category }
                } else {
                    do {
                        // Temporário vai sempre pra Lixeira: o critério "parado" é
                        // heurístico, então o erro tem de continuar recuperável.
                        if permanently && !item.isTemp {
                            try FileManager.default.removeItem(at: item.url)
                        } else {
                            try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                        }
                        ok = true
                    } catch {
                        // Se o path já sumiu (uma ferramenta regenerou/removeu entre
                        // o scan e o confirm), é benigno: some da lista, não conta falha.
                        if !FileManager.default.fileExists(atPath: item.url.path) {
                            gone = true
                        } else if firstReason == nil {
                            firstReason = DiskScanner.deleteFailureReason(error)
                            firstFailedCategory = item.category
                        }
                    }
                }
                if ok {
                    if item.isTemp { tempTrashedBytes += itemFreed }
                    freed += itemFreed
                    count += 1
                    byCategory[item.category, default: 0] += itemFreed
                } else if !gone {
                    anyFailed = true
                }
                // Feedback imediato: some da lista assim que o item vai pra Lixeira
                // (ou se já tinha sumido), sem esperar o rescan completo do final.
                let drop = ok || gone
                let why = refusal
                let note = rowNote
                DispatchQueue.main.async {
                    self?.deletingDone += 1
                    if drop { self?.targets.removeAll { $0.id == item.id } }
                    if let note, let i = self?.targets.firstIndex(where: { $0.id == item.id }) {
                        self?.targets[i].detailOverride = note
                    }
                    // Recusa do git: a linha fica, com o motivo no lugar da descrição.
                    if let why, let i = self?.targets.firstIndex(where: { $0.id == item.id }) {
                        var first = why.split(whereSeparator: \.isNewline).first.map(String.init) ?? why
                        if first.hasPrefix("fatal: ") { first.removeFirst("fatal: ".count) }
                        self?.targets[i].detailOverride = L10n.worktreeRefused(first)
                    }
                }
            }
            let freedFinal = freed, countFinal = count, categories = byCategory
            let undoFinal = undo
            let wt = (wtOK, wtLocked, wtDirty, wtOther, wtPruned, wtFreed)
            let failed = anyFailed, failReason = firstReason, failCategory = firstFailedCategory
            let tempTrashedFinal = tempTrashedBytes
            DispatchQueue.main.async {
                CleanLog.record(bytes: freedFinal, count: countFinal, byCategory: categories, source: source)
                if !undoFinal.isEmpty { self?.worktreeUndo = undoFinal }
                Analytics.worktreesRemoved(source: source.rawValue, ok: wt.0, refusedLocked: wt.1, refusedDirty: wt.2,
                                           refusedOther: wt.3, pruned: wt.4, freedBytes: wt.5)
                self?.lastFreedBytes = freedFinal
                // Modo permanente com temporários no lote: eles foram pra Lixeira. A
                // mensagem conta só o que saiu de vez e avisa o resto à parte.
                self?.lastDeletePermanent = permanently && freedFinal > tempTrashedFinal
                self?.lastTempTrashedBytes = permanently ? tempTrashedFinal : 0
                self?.justCleaned = true
                self?.deleting = false
                Analytics.deleteConfirmed(mode: permanently ? "permanent" : "trash",
                                          freedBytes: freedFinal, itemCount: countFinal, byCategory: categories,
                                          trigger: source.rawValue)
                if failed { Analytics.failure("delete", reason: failReason, kind: failCategory) }
                // Sem rescan completo: os itens já saíram da lista um a um, então
                // só atualizamos o disponível real (statfs) — reflete na hora o que
                // foi de fato liberado. Deleção permanente sobe o livre; Lixeira
                // não (o espaço só volta ao esvaziar). Rescan manual pelo botão,
                // exceto se esta limpeza abandonou um scan em andamento.
                self?.refreshDiskSpace()
                if rescanAfter { self?.scan(trigger: "post_action") }
            }
        }
    }

    /// Classifica um erro de deleção num rótulo genérico ("permission" | "busy" |
    /// "other") pro analytics — nunca expõe caminho ou nome. "notFound" é tratado
    /// à parte no delete (path que sumiu = benigno, não é falha).
    static func deleteFailureReason(_ error: Error) -> String {
        let ns = error as NSError
        // POSIX pode vir direto ou embrulhado no NSUnderlyingErrorKey.
        let posix: Int32? = {
            if ns.domain == NSPOSIXErrorDomain { return Int32(ns.code) }
            if let u = ns.userInfo[NSUnderlyingErrorKey] as? NSError,
               u.domain == NSPOSIXErrorDomain { return Int32(u.code) }
            return nil
        }()
        if let posix {
            switch posix {
            case EACCES, EPERM: return "permission"
            case EBUSY, ETXTBSY: return "busy"
            default: break
            }
        }
        if ns.domain == NSCocoaErrorDomain {
            switch ns.code {
            case NSFileWriteNoPermissionError, NSFileReadNoPermissionError: return "permission"
            case NSFileNoSuchFileError, NSFileReadNoSuchFileError: return "notFound"
            default: break
            }
        }
        return "other"
    }

    /// Varredura completa, síncrona — compartilhada entre o scan() assíncrono
    /// da UI e o modo CLI.
    /// `onBatch` (GUI): recebe o resultado de cada scanner assim que ele termina,
    /// pra popular a lista progressivamente em vez de esperar todos os 15 (o disco
    /// cheio faz a varredura levar dezenas de segundos). O CLI passa nil e só usa
    /// o retorno final. A ordem dos scanners é do mais valioso pro menos (dev
    /// primeiro) pra o usuário ver logo os grandes recuperáveis.
    func collectAll(timings: ScanTimings = ScanTimings(),
                    onBatch: (([CleanTarget]) -> Void)? = nil) -> [CleanTarget] {
        unsavedCacheLock.lock(); unsavedCache.removeAll(); unsavedCacheLock.unlock()
        // Scanners que varrem áreas suscetíveis a file-provider órfão / iCloud
        // dataless (~/Library/Containers, ~/Library/Application Support, pastas do
        // usuário) rodam com teto de tempo: se o getattrlistbulk travar no kernel,
        // a thread é abandonada e o scan segue, em vez de wedgar a varredura toda.
        // (O CLI usa um teto maior, cliFolderScanTimeout, e avisa o que pulou.)
        // Ordem = ordem de início: primeiro os tiers LIMPÁVEIS que não tocam áreas
        // de nuvem; por último os suscetíveis a wedge (esses com teto).
        let jobs: [ScanJob] = [
            ("development", scanDevelopment, false), ("derived_data", scanDerivedData, false),
            ("watched", scanWatched, false),
            ("library", scanLibrary, false), ("docker", scanDocker, false),
            ("cache_home", scanCacheHome, false), ("stray_git", scanStrayGit, false),
            ("updater_caches", scanAppUpdaterCaches, false), ("agent_versions", scanAgentVersions, false),
            ("runtime_versions", scanRuntimeVersions, false),
            ("device_support", scanDeviceSupportVersions, false),
            ("orphaned_leftovers", scanOrphanedLeftovers, false), ("git_bloat", scanGitBloat, false),
            // git_ignored depois de worktrees: no mesmo caminho, vale a worktree.
            ("worktrees", scanWorktrees, false), ("git_ignored", scanGitIgnored, false),
            ("trash", scanTrash, false),
            ("temp_files", scanTempFiles, false),
            ("vm_disks", scanVMDisks, false), ("unrecognized_caches", scanUnrecognizedCaches, false),
            ("orphaned_app_data", scanOrphanedAppData, true), ("info", scanInfo, true),
            ("app_support", scanAppSupport, true), ("big_files", scanBigFiles, true),
        ]
        let limit = onBatch != nil ? Self.folderScanTimeout : Self.cliFolderScanTimeout
        var found = runScanJobs(jobs, timings: timings, boundedLimit: limit, onBatch: onBatch)
        // Dedupe por path: scanners podem se sobrepor (ex.: órfão curado vs
        // generalizado no mesmo bundle-id). Mantém a primeira ocorrência.
        var seen = Set<String>()
        found = found.filter { seen.insert($0.dedupeKey).inserted }
        found = Self.reconcileGitIgnored(found)
        found.sort { $0.bytes > $1.bytes }
        return found
    }

    typealias ScanJob = (name: String, run: () -> [CleanTarget], bounded: Bool)

    /// Roda as etapas em paralelo (largura fixa) e devolve os resultados na
    /// ordem das etapas, não na de término. Etapa `bounded` que passar de
    /// `boundedLimit` é abandonada (resultado vazio) e registrada em `timings`.
    func runScanJobs(_ jobs: [ScanJob], timings: ScanTimings, boundedLimit: TimeInterval,
                     onBatch: (([CleanTarget]) -> Void)? = nil) -> [CleanTarget] {
        timings.expect(jobs.count)
        // Os scanners são independentes (I/O de disco; o único cache em comum,
        // unsavedCache, tem lock). `results` guarda por índice.
        let results = ScanResults(count: jobs.count)
        let slots = DispatchSemaphore(value: Self.scanParallelism)
        let group = DispatchGroup()
        for (i, job) in jobs.enumerated() {
            slots.wait()
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                defer { slots.signal(); group.leave() }
                timings.begin(job.name)
                let t0 = Date()
                var timedOut = false
                let r: [CleanTarget]
                if job.bounded {
                    if let v = self.bounded(boundedLimit, job.run) { r = v } else { r = []; timedOut = true }
                } else {
                    r = job.run()
                }
                timings.end(job.name, ms: Int(Date().timeIntervalSince(t0) * 1000), timedOut: timedOut)
                if let onBatch, !r.isEmpty { onBatch(r) }
                results.set(i, r)
            }
        }
        group.wait()
        return results.all
    }

    // MARK: private

    func diskSpace() -> (Int64, Int64) {
        // statfs = leitura direta do filesystem, sem o cache de resourceValues
        // (volumeAvailableCapacityForImportantUsage fica preso à instância da URL
        // e não refletia a deleção na hora).
        var st = statfs()
        if statfs(NSHomeDirectory(), &st) == 0 {
            let bsize = Int64(st.f_bsize)
            let free = Int64(st.f_bavail) * bsize
            let total = Int64(st.f_blocks) * bsize
            return (free, total)
        }
        return (0, 0)
    }

    private func size(of url: URL) -> Int64 {
        var newest: Date? = nil
        return size(of: url, newest: &newest)
    }

    /// Igual ao size(of:), mas no mesmo walk captura o mtime mais recente
    /// (arquivo mais novo dentro do alvo) — custo ~zero, é o mesmo getattr.
    private func size(of url: URL, newest: inout Date?) -> Int64 { Self.size(of: url, newest: &newest) }

    private static func size(of url: URL, newest: inout Date?) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .contentModificationDateKey]
        guard let en = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: keys, options: []
        ) else { return 0 }
        var total: Int64 = 0
        var maxDate: Date? = nil
        for case let f as URL in en {
            if let v = try? f.resourceValues(forKeys: Set(keys)) {
                total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                if let d = v.contentModificationDate, d > (maxDate ?? .distantPast) { maxDate = d }
            }
        }
        // considera o mtime do próprio diretório-raiz (pasta tocada/vazia)
        if let dv = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           dv > (maxDate ?? .distantPast) { maxDate = dv }
        newest = maxDate
        return total
    }

    /// Descobre sozinho build artifacts nas pastas de projeto (DevRoots, sem config de path).
    /// Nomes de build artifacts reconhecidos (também a lista
    /// de categorias que o analytics aceita pra esses itens).
    static let artifactNames: Set<String> = [
        "build", ".build", "node_modules", "Pods", "DerivedData",
        ".venv", "venv", ".next", ".turbo", ".parcel-cache", "__pycache__", "Carthage",
        "target", "dist",
        // + stacks (paridade com o kondo): nomes específicos entram direto;
        // nomes genéricos (vendor/bin/obj/_build/deps) exigem marcador no guard.
        ".gradle", ".dart_tool", ".terraform", ".stack-work", ".godot", ".import",
        "zig-cache", "zig-out", ".svelte-kit", ".nuxt", ".angular", "elm-stuff",
        "vendor", "_build", "deps", "bin", "obj",
    ]

    /// Pasta com nome de artifact que conta como build regenerável. Uma pasta
    /// com `.git` próprio (worktree ou repo aninhado chamado `build`, `dist`…)
    /// nunca conta: é código do usuário e iria inteira pra Lixeira como "seguro",
    /// sem passar pelo `git worktree remove` e com mudanças não commitadas dentro.
    static func isBuildArtifact(_ url: URL, names: Set<String> = artifactNames) -> Bool {
        let name = url.lastPathComponent
        guard names.contains(name) else { return false }
        let fm = FileManager.default
        guard !fm.fileExists(atPath: url.appendingPathComponent(".git").path) else { return false }
        let projectDir = url.deletingLastPathComponent()
        func has(_ file: String) -> Bool {
            fm.fileExists(atPath: projectDir.appendingPathComponent(file).path)
        }
        func hasExt(_ ext: String) -> Bool {
            (try? fm.contentsOfDirectory(atPath: projectDir.path))?.contains { $0.hasSuffix("." + ext) } ?? false
        }
        switch name {
        case "target": return has("Cargo.toml") || has("pom.xml") || has("build.sbt") || isCargoTarget(url)  // Rust/Maven/SBT
        case "dist": return has("package.json")                                          // JS
        case "vendor": return has("go.mod") || has("composer.json")                      // Go/PHP
        case "_build", "deps": return has("mix.exs")                                      // Elixir
        case "bin", "obj": return hasExt("csproj") || hasExt("sln") || hasExt("fsproj") || hasExt("vbproj")  // .NET
        default: return true
        }
    }

    /// Até que profundidade (abaixo de cada raiz) entra qualquer build artifact.
    static let artifactScanDepth = 3
    /// Mais fundo que isso só entra o `target` do cargo, reconhecido pela
    /// etiqueta que o próprio cargo grava. Medido em 2026-12-16 nesta máquina:
    /// listar até 6 níveis sem entrar em `.git` nem em pasta de build leva
    /// 0,35 s (16 mil pastas), contra 0,07 s até 3.
    static let deepScanDepth = 6
    /// Teto de pastas listadas por raiz na parte funda: uma raiz enorme (um
    /// dataset dentro de ~/dev) não pode prender o scan.
    static let deepScanBudget = 60_000

    /// Pasta `target` do cargo, reconhecida pelo que o próprio cargo grava nela:
    /// `CACHEDIR.TAG` com a assinatura do padrão e o nome do cargo (outras
    /// ferramentas usam a mesma assinatura) ou `.rustc_info.json`. Conferido no
    /// cargo 1.97. Vale sem `Cargo.toml` ao lado (CARGO_TARGET_DIR, workspace).
    static func isCargoTarget(_ url: URL) -> Bool {
        guard url.lastPathComponent == "target" else { return false }
        func isFile(_ name: String) -> Bool {
            var st = stat()
            return lstat(url.appendingPathComponent(name).path, &st) == 0 && st.st_mode & S_IFMT == S_IFREG
        }
        if isFile("CACHEDIR.TAG"),
           let h = FileHandle(forReadingAtPath: url.appendingPathComponent("CACHEDIR.TAG").path) {
            defer { try? h.close() }
            let head = String(decoding: h.readData(ofLength: 512), as: UTF8.self)
            if head.hasPrefix("Signature: 8a477f597d28d172789f06886806bc55"), head.contains("cargo") { return true }
        }
        return isFile(".rustc_info.json")
    }

    /// O artifact tem arquivo versionado no git? Então é código do projeto, não
    /// build: o `build/` de recursos do electron-builder, um `vendor/` do Go
    /// commitado. Apagar levaria junto as mudanças não commitadas lá dentro.
    /// Fora de repo (git sai com 128) ou sem git instalado: false, como antes.
    static func hasTrackedFiles(_ url: URL) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", url.deletingLastPathComponent().path, "ls-files", "--error-unmatch", "--",
                       url.lastPathComponent]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    /// Nomes das subpastas de `path` (sem links), pelo tipo que o `readdir` já
    /// traz: sem um stat por arquivo. Medido em 2026-12-16 nesta máquina: a busca
    /// com `contentsOfDirectory` + `resourceValues` levava 2,2 s a mais que isto.
    static func subdirectories(of path: String) -> [String] {
        guard let d = opendir(path) else { return [] }
        defer { closedir(d) }
        var out: [String] = []
        while let e = readdir(d) {
            let name = withUnsafeBytes(of: e.pointee.d_name) { raw in
                String(decoding: raw.prefix(Int(e.pointee.d_namlen)), as: UTF8.self)
            }
            if name == "." || name == ".." { continue }
            var isDir = Int32(e.pointee.d_type) == DT_DIR
            if Int32(e.pointee.d_type) == DT_UNKNOWN {   // sistema de arquivos sem o tipo: pergunta
                var st = stat()
                isDir = lstat(path + "/" + name, &st) == 0 && st.st_mode & S_IFMT == S_IFDIR
            }
            if isDir { out.append(name) }
        }
        return out
    }

    /// 1ª passada (barata) do scanner de desenvolvimento: só desce as raízes e
    /// coleta os candidatos a artifact, nenhum sizing aqui. O sizing (walk
    /// recursivo de cada node_modules/.venv/.build) é o gargalo: separá-lo deixa
    /// paralelizar na 2ª passada. Cada pasta entra uma vez, mesmo alcançável
    /// por dois caminhos (link entre raízes).
    /// Nomes genéricos ('target', 'vendor', 'bin'…) só contam como artifact
    /// regenerável se o projeto tiver o marcador do ecossistema, pra nunca
    /// apagar pasta de dados do usuário. Nomes específicos passam direto.
    /// Qualquer artifact tem de estar dentro de um projeto (DevRoots.isInsideProject):
    /// `build/` com fotos numa pasta de trabalho não é build de nada.
    /// `excluded`: pastas que o usuário tirou da busca, puladas com tudo dentro.
    /// Não sai do volume da raiz (um servidor montado dentro dela).
    static func artifactCandidates(in roots: [URL], names: Set<String> = artifactNames,
                                   excluded: Set<String> = []) -> [URL] {
        var candidates: [URL] = []
        var seen = Set<String>()
        func add(_ url: URL) {
            if let id = DevRoots.identity(url, followLink: false), seen.insert(id).inserted { candidates.append(url) }
        }
        for root in roots {
            guard let rootDevice = DevRoots.device(root.resolvingSymlinksInPath()) else { continue }
            var budget = deepScanBudget
            func recurse(_ dir: URL, depth: Int) {
                guard depth <= deepScanDepth else { return }
                if depth > artifactScanDepth {
                    guard budget > 0 else { return }
                    budget -= 1
                }
                for name in subdirectories(of: dir.path) {
                    let item = dir.appendingPathComponent(name, isDirectory: true)
                    if DevRoots.isUnderExcluded(item.path, excluded) || DevRoots.device(item) != rootDevice { continue }
                    if depth <= artifactScanDepth {
                        // não desce dentro do artifact
                        if isBuildArtifact(item, names: names) {
                            if isCargoTarget(item) || DevRoots.isInsideProject(item, root: root) { add(item) }
                            continue
                        }
                    } else if names.contains(name) {
                        // Mais fundo só o target do cargo. Outra pasta de build não é
                        // descida: um node_modules aninhado levaria minutos.
                        if isCargoTarget(item) { add(item) }
                        continue
                    }
                    if name == ".git" { continue }   // histórico do repo: nada de build lá dentro
                    recurse(item, depth: depth + 1)
                }
            }
            recurse(root, depth: 0)
        }
        return candidates
    }

    private func scanDevelopment() -> [CleanTarget] {
        let candidates = Self.artifactCandidates(in: DevRoots.existing(home: home),
                                                 excluded: DevRoots.excludedPaths(.standard))

        // 2ª passada (cara): dimensiona os candidatos em paralelo (I/O + getattr
        // por arquivo). Cada índice é escrito por exatamente uma iteração do
        // concurrentPerform, então não precisa de lock. Os nil (abaixo do piso)
        // caem no compactMap no fim.
        var sized = [CleanTarget?](repeating: nil, count: candidates.count)
        sized.withUnsafeMutableBufferPointer { buf in
            DispatchQueue.concurrentPerform(iterations: candidates.count) { i in
                let item = candidates[i]
                // Arquivo versionado dentro = código do projeto, não build.
                guard !Self.hasTrackedFiles(item) else { return }
                var newest: Date? = nil
                let b = size(of: item, newest: &newest)
                guard b > minBytes else { return }
                let projectDir = item.deletingLastPathComponent()
                var stale: Int? = nil
                if let last = projectActivity(from: projectDir) {
                    stale = max(0, Int(Date().timeIntervalSince(last) / 86_400))
                }
                let isStale = (stale ?? 0) >= Prefs.staleThresholdDays
                var t = CleanTarget(
                    url: item,
                    label: "\(projectDir.lastPathComponent)/\(item.lastPathComponent)",
                    detailKey: \.devArtifact,
                    tier: .safe,
                    bytes: b,
                    staleDays: stale,
                    lastModified: newest,
                    unsavedWork: isStale && hasUnsavedWork(projectDir)
                )
                t.isProjectArtifact = true
                buf[i] = t
            }
        }
        return sized.compactMap { $0 }
    }

    /// Pastas grandes ignoradas pelo git nos projetos (ver GitIgnored.swift).
    /// O git roda em paralelo por repo; a medição também.
    private func scanGitIgnored() -> [CleanTarget] {
        let excluded = DevRoots.excludedPaths(.standard)
        let repos = Self.gitRepos(in: DevRoots.existing(home: home), excluded: excluded)
        let perRepo = Slots<(repo: URL, dirs: [URL])>(count: repos.count)
        DispatchQueue.concurrentPerform(iterations: repos.count) { i in
            perRepo.set(i, (repos[i], Self.ignoredDirectories(in: repos[i]) ?? []))
        }
        var owners: [String: URL] = [:]
        for r in perRepo.all { for d in r.dirs { owners[d.path] = r.repo } }
        let owner = owners
        let candidates = Self.gitIgnoredCandidates(perRepo.all.flatMap(\.dirs), excluded: excluded)
        let sized = Slots<CleanTarget>(count: candidates.count)
        DispatchQueue.concurrentPerform(iterations: candidates.count) { i in
            let item = candidates[i]
            var newest: Date? = nil
            let b = size(of: item, newest: &newest)
            guard b >= Self.gitIgnoredMinBytes, let repo = owner[item.path] else { return }
            let rel = String(item.path.dropFirst(repo.path.count + 1))
            var t = CleanTarget(url: item, label: "\(repo.lastPathComponent)/\(rel)",
                                detailKey: \.gitIgnoredDetail, tier: .info, bytes: b, lastModified: newest,
                                categoryOverride: "git_ignored")
            t.isGitIgnored = true
            sized.set(i, t)
        }
        return sized.all
    }

    /// Teto por pasta observada: uma pasta enorme ou na nuvem não pode prender
    /// o scan. Abaixo do watchdog (scanStageStallSeconds), que vale pra etapa.
    static let watchedFolderTimeout: TimeInterval = 15

    /// Pastas que o usuário observa: medidas inteiras, com a variação da semana.
    /// Se a medida não termina a tempo, mostra a última conhecida e diz isso.
    private func scanWatched() -> [CleanTarget] {
        let paths = WatchedFolders.paths()
        let rows = Slots<CleanTarget>(count: paths.count)
        DispatchQueue.concurrentPerform(iterations: paths.count) { i in
            let url = URL(fileURLWithPath: paths[i], isDirectory: true)
            // Com a pasta de cima: "logs" sozinho não diz de qual projeto é.
            let parent = url.deletingLastPathComponent().lastPathComponent
            var t = CleanTarget(url: url, label: "\(parent)/\(url.lastPathComponent)", detailKey: \.watchedDetail,
                                tier: .watched, bytes: 0, categoryOverride: "watched")
            // O teste de existência também tem teto: num servidor que caiu, trava.
            let measured: (found: Bool, bytes: Int64, newest: Date?)? = bounded(Self.watchedFolderTimeout) {
                guard FileManager.default.fileExists(atPath: url.path) else { return (false, 0, nil) }
                var newest: Date? = nil
                let b = Self.size(of: url, newest: &newest)
                return (true, b, newest)
            }
            if let (found, b, newest) = measured {
                guard found else {
                    t.detailOverride = L10n.watchedMissing
                    rows.set(i, t)
                    return
                }
                t.bytes = b
                t.lastModified = newest
                if let c = WatchedFolders.record(url.path, bytes: b) {
                    t.growthNote = c.delta > 0 ? L10n.growthBadgeGrew(size: fmt(c.delta), days: c.days)
                                               : L10n.watchedShrank(size: fmt(-c.delta), days: c.days)
                }
            } else {
                let last = WatchedFolders.lastKnown(url.path)
                t.bytes = last?.bytes ?? 0
                t.detailOverride = L10n.watchedTooSlow(last.map { relativeAge(Date(timeIntervalSince1970: $0.at)) })
            }
            rows.set(i, t)
        }
        return rows.all
    }

    /// DerivedData quebrado por projeto (em vez de um blob único): cada
    /// subpasta vira uma linha. O projeto dono vem do info.plist
    /// (WorkspacePath) — quando existe, a linha ganha o nome da pasta do
    /// projeto e herda a detecção de staleness. Pastas de sistema
    /// (ModuleCache.noindex…) aparecem com o nome cru, sem staleness.
    private func scanDerivedData() -> [CleanTarget] {
        let dd = home.appendingPathComponent("Library/Developer/Xcode/DerivedData")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dd, includingPropertiesForKeys: [.isDirectoryKey], options: []
        ) else { return [] }
        var out: [CleanTarget] = []
        for item in items {
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { continue }
            var newest: Date? = nil
            let b = size(of: item, newest: &newest)
            guard b > minBytes else { continue }

            let raw = item.lastPathComponent
            // "Projeto-hash" -> "Projeto"; nomes sem hash (ModuleCache.noindex) ficam como estão.
            var project = raw.contains("-")
                ? raw.components(separatedBy: "-").dropLast().joined(separator: "-")
                : raw
            var stale: Int? = nil
            var unsaved = false
            if let ws = workspacePath(of: item) {
                let projDir = ws.deletingLastPathComponent()
                project = projDir.lastPathComponent // desambigua clones/worktrees do mesmo app
                if let last = projectActivity(from: projDir) {
                    stale = max(0, Int(Date().timeIntervalSince(last) / 86_400))
                }
                if (stale ?? 0) >= Prefs.staleThresholdDays {
                    unsaved = hasUnsavedWork(projDir)
                }
            }
            out.append(CleanTarget(url: item, label: "DerivedData/\(project)",
                                   detailKey: \.xcodeDerived, tier: .safe, bytes: b,
                                   staleDays: stale, lastModified: newest, unsavedWork: unsaved))
        }
        return out
    }

    /// Workspace/projeto que gerou a pasta de DerivedData (info.plist do Xcode).
    private func workspacePath(of derived: URL) -> URL? {
        let plist = derived.appendingPathComponent("info.plist")
        guard let data = try? Data(contentsOf: plist),
              let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
                  as? [String: Any],
              let path = dict["WorkspacePath"] as? String else { return nil }
        return URL(fileURLWithPath: path)
    }

    /// Cache por scan: projeto -> tem trabalho não salvo (evita repetir o
    /// `git status` quando vários artifacts pertencem ao mesmo projeto).
    /// Protegido por lock: o sizing de ~/Development roda em paralelo
    /// (concurrentPerform) e vários workers podem tocar o cache ao mesmo tempo.
    private var unsavedCache: [String: Bool] = [:]
    private let unsavedCacheLock = NSLock()

    /// true se o repo tem mudanças não commitadas ou commits não pushados.
    /// Só é chamado pra projetos PARADOS (é onde o aviso importa: trabalho
    /// esquecido sem backup no remoto). Local, via /usr/bin/git — sem rede.
    private func hasUnsavedWork(_ dir: URL) -> Bool {
        unsavedCacheLock.lock()
        let cached = unsavedCache[dir.path]
        unsavedCacheLock.unlock()
        if let cached { return cached }
        // git roda FORA do lock (é o custo real): no pior caso dois workers
        // checam o mesmo projeto uma vez — resultado idêntico, sem corromper o dict.
        let result = checkUnsavedWork(dir)
        unsavedCacheLock.lock()
        unsavedCache[dir.path] = result
        unsavedCacheLock.unlock()
        return result
    }

    private func checkUnsavedWork(_ dir: URL) -> Bool {
        func git(_ args: [String]) -> String? { runGit(["-C", dir.path] + args) }
        // mudanças não commitadas (ignora untracked: menos ruído, mais rápido)
        if let status = git(["status", "--porcelain", "--untracked-files=no"]), !status.isEmpty {
            return true
        }
        // commits locais que não existem em nenhum remote
        if let ahead = git(["log", "--branches", "--not", "--remotes", "--oneline", "-1"]), !ahead.isEmpty {
            return true
        }
        return false
    }

    /// Diretório git real de `dir`. Normalmente é `dir/.git` (pasta), mas em
    /// git worktrees (e submódulos) `.git` é um ARQUIVO com `gitdir: <path>`
    /// apontando pro gitdir real — ex.: `<repo>/.git/worktrees/<nome>`, onde
    /// ficam o HEAD/index daquele worktree. Sem seguir esse ponteiro, a
    /// staleness de worktree cairia no mtime da pasta (impreciso).
    private func gitDir(at dir: URL) -> URL? {
        let fm = FileManager.default
        let dotGit = dir.appendingPathComponent(".git")
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: dotGit.path, isDirectory: &isDir) else { return nil }
        if isDir.boolValue { return dotGit }
        // `.git` é arquivo: primeira linha "gitdir: <path>" (relativo ou absoluto).
        guard let content = try? String(contentsOf: dotGit, encoding: .utf8) else { return nil }
        for line in content.split(whereSeparator: \.isNewline) {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("gitdir:") else { continue }
            let p = t.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
            guard !p.isEmpty else { return nil }
            return p.hasPrefix("/")
                ? URL(fileURLWithPath: p)
                : dir.appendingPathComponent(p).standardizedFileURL
        }
        return nil
    }

    /// Última atividade do projeto, 100% local: mtime do index/HEAD do git
    /// (commit/checkout/uso do git). Segue o ponteiro `gitdir:` em worktrees.
    /// Sobe até 3 níveis pra achar o .git de monorepos. Sem git, cai pro
    /// mtime da pasta do projeto.
    private func projectActivity(from dir: URL) -> Date? {
        let fm = FileManager.default
        func mtime(_ url: URL) -> Date? {
            (try? fm.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        }
        var probe = dir
        for _ in 0..<4 {
            // A home (e acima) nunca é raiz de projeto — um ~/.git solto
            // (dotfiles) contaminaria a data de projetos sem git.
            guard probe.path != home.path, probe.path != "/" else { break }
            if let git = gitDir(at: probe) {
                let dates = [git.appendingPathComponent("index"),
                             git.appendingPathComponent("HEAD")].compactMap(mtime)
                if let latest = dates.max() { return latest }
            }
            probe = probe.deletingLastPathComponent()
        }
        return mtime(dir)
    }

    /// Alvos conhecidos de caches dev na home (~/Library e dotfiles).
    /// Cobre toolchains (Xcode, Gradle, npm…), editores e ferramentas de IA
    /// (pesos de modelo do Ollama/LM Studio/HuggingFace, que passam de
    /// dezenas de GB fácil).
    private func scanLibrary() -> [CleanTarget] {
        let specs = Self.librarySpecs
        var out: [CleanTarget] = []
        for (rel, label, tier, detail) in specs {
            let url = home.appendingPathComponent(rel)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            var newest: Date? = nil
            let b = size(of: url, newest: &newest)
            if b > minBytes {
                out.append(CleanTarget(url: url, label: label, detailKey: detail, tier: tier, bytes: b, lastModified: newest))
            }
        }
        return out
    }

    /// Alvos fixos sob a home (caminho relativo, label, tier, descrição). Também
    /// usado pelo scanAppSupport pra não contar duas vezes o que já é item aqui.
    static let librarySpecs: [(String, String, Tier, KeyPath<L, String>)] = [
            // Xcode & Apple (DerivedData e DeviceSupport têm scanner próprio)
            ("Library/Developer/Xcode/Archives", "Xcode Archives", .caution, \.xcodeArchives),
            ("Library/Developer/XcodeBuildMCP/workspaces", "workspaces", .safe, \.xcodeBuildMCP),
            ("Library/Developer/XCTestDevices", "XCTestDevices", .safe, \.xctestDevices),
            ("Library/Caches/org.swift.swiftpm", "org.swift.swiftpm", .safe, \.swiftpmCache),
            // Pacotes incrementais que o Xcode guarda ao instalar apps em iPhone/iPad
            // (o próximo install volta a ser completo, depois incremental de novo).
            ("Library/Containers/com.apple.CoreDevice.CoreDeviceService/Data/Library/Caches/AppInstallationBinaryDeltas",
             "Xcode: deltas de instalação", .safe, \.xcodeInstallDeltas),
            ("Library/Developer/Toolchains-disabled", "Toolchains desativadas", .caution, \.toolchainsDisabled),
            ("Library/Caches/CocoaPods", "CocoaPods", .safe, \.pkgCache),
            // Package managers / linguagens
            ("Library/Caches/Homebrew", "Homebrew", .safe, \.homebrewCache),
            ("Library/Caches/Yarn", "Yarn", .safe, \.yarnCache),
            ("Library/Caches/pnpm", "pnpm", .safe, \.pkgCache),
            (".npm", "npm", .safe, \.pkgCache),
            (".bun/install/cache", "Bun", .safe, \.pkgCache),
            ("Library/Caches/pip", "pip", .safe, \.pipCache),
            ("Library/Caches/uv", "uv", .safe, \.pkgCache),
            ("Library/Caches/go-build", "Go build", .safe, \.devArtifact),
            ("go/pkg/mod", "Go modules", .caution, \.depsCache),
            (".gradle/caches", "Gradle", .caution, \.depsCache),
            (".m2/repository", "Maven", .caution, \.depsCache),
            (".cargo/registry", "Cargo", .caution, \.depsCache),
            (".pub-cache", "Flutter pub", .caution, \.depsCache),
            // Android SDK / emulador
            ("Library/Android/sdk/system-images", "Android system images", .caution, \.androidSdkImages),
            (".android/avd", "Android AVDs", .caution, \.androidAvd),
            // Editores / IDEs
            ("Library/Application Support/Code/CachedData", "VS Code (CachedData)", .safe, \.editorCache),
            ("Library/Application Support/Code/Cache", "VS Code (Cache)", .safe, \.editorCache),
            ("Library/Application Support/Cursor/CachedData", "Cursor (CachedData)", .safe, \.editorCache),
            ("Library/Application Support/Cursor/Cache", "Cursor (Cache)", .safe, \.editorCache),
            ("Library/Caches/JetBrains", "JetBrains", .caution, \.jetbrainsCache),
            // Ferramentas de IA (pesos de modelo)
            (".ollama/models", "Ollama", .caution, \.aiModels),
            (".cache/huggingface", "Hugging Face", .caution, \.aiModels),
            (".lmstudio/models", "LM Studio", .caution, \.aiModels),
            (".cache/lm-studio", "LM Studio (legado)", .caution, \.aiModels),
            ("Library/Application Support/Claude/vm_bundles", "Claude Desktop (VM)", .caution, \.claudeVMBundles),
            // Outros
            ("Library/Caches/ms-playwright", "ms-playwright", .caution, \.playwrightCache),
            ("Library/Caches/Google", "Google", .caution, \.googleCache),
            // 1.18.1: os mais comuns entre os caches não reconhecidos que chegaram
            // no analytics (cache_unrecognized_item, dez/2026). Ferramentas de dev
            // que regeneram sozinhas = seguro.
            ("Library/Caches/Mozilla.sccache", "sccache", .safe, \.compilerCache),
            ("Library/Caches/ccache", "ccache", .safe, \.compilerCache),
            ("Library/Caches/vscode-cpptools", "VS Code C/C++ (IntelliSense)", .safe, \.editorCache),
            ("Library/Caches/dotslash", "DotSlash", .safe, \.pkgCache),
            ("Library/Caches/puccinialin", "Rust (maturin/puccinialin)", .safe, \.pkgCache),
            // Só uma máquina conferida (pkg/<versão>): cuidado até ter mais certeza.
            ("Library/Caches/copilot", "GitHub Copilot CLI", .caution, \.pkgCache),
            ("Library/Caches/claude-cli-nodejs", "Claude Code (logs de MCP)", .safe, \.appLogs),
            // Poetry guarda os virtualenvs dos projetos aqui: recriar custa um install.
            ("Library/Caches/pypoetry", "Poetry", .caution, \.poetryCache),
            // Navegadores e Spotify: regeneram, mas apagar com o app aberto pode
            // corromper o cache em uso. Cuidado, nunca pré-selecionado.
            ("Library/Caches/Firefox", "Firefox", .caution, \.browserCache),
            ("Library/Caches/BraveSoftware", "Brave", .caution, \.browserCache),
            ("Library/Caches/com.brave.Browser", "Brave (WebKit)", .caution, \.browserCache),
            ("Library/Caches/Arc", "Arc", .caution, \.browserCache),
            ("Library/Caches/company.thebrowser.Browser", "Arc (WebKit)", .caution, \.browserCache),
            ("Library/Caches/net.imput.helium", "Helium", .caution, \.browserCache),
            ("Library/Caches/com.spotify.client", "Spotify", .caution, \.spotifyCache),
        ]

    /// Pastas de ~/Library/Caches que a tabela acima já reconhece (fonte única:
    /// o relatório de caches não reconhecidos não pode divergir dela).
    static let recognizedCacheNames: Set<String> = Set(librarySpecs.compactMap { spec in
        let prefix = "Library/Caches/"
        guard spec.0.hasPrefix(prefix) else { return nil }
        let rest = String(spec.0.dropFirst(prefix.count))
        return rest.contains("/") ? nil : rest
    })

    /// Caches em ~/.cache (padrão XDG): uv, codex, puppeteer e afins vivem aqui,
    /// não em ~/Library/Caches — por isso o scanLibrary os perdia. Tudo em
    /// ~/.cache é, por definição, regenerável (tier seguro). Pula os que já têm
    /// scanner próprio com tier caution (modelos de IA) pra não duplicar/rebaixar.
    /// Sobras paradas há 1 dia ou mais em `/private/tmp` e no `$TMPDIR`
    /// (regras em `TempFiles`). Tier cuidado, exceto o que se refaz sozinho e
    /// está parado há `TempFiles.safeIdle` (aí seguro).
    private func scanTempFiles() -> [CleanTarget] {
        let now = Date()
        return TempFiles.scan(minBytes: minBytes, now: now).map { n in
            let kind = TempFiles.kind(of: n.url)
            return CleanTarget(url: n.url, label: TempFiles.label(for: n.url), detailKey: kind.detailKey,
                               tier: TempFiles.tier(n.url, kind: kind, newest: n.newest, now: now),
                               bytes: n.bytes, lastModified: n.newest,
                               categoryOverride: kind.category, isTemp: true)
        }
    }

    private func scanCacheHome() -> [CleanTarget] {
        let cache = home.appendingPathComponent(".cache")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: cache, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        // Já cobertos com tier próprio (caution) no scanLibrary: não duplicar.
        let handledElsewhere: Set<String> = ["huggingface", "lm-studio"]
        var out: [CleanTarget] = []
        for item in items {
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir, !handledElsewhere.contains(item.lastPathComponent) else { continue }
            let b = size(of: item)
            if b > minBytes {
                out.append(CleanTarget(url: item, label: item.lastPathComponent,
                                       detailKey: \.pkgCache, tier: .safe, bytes: b))
            }
        }
        return out
    }

    /// Atualizações já baixadas de apps Electron/Squirrel em ~/Library/Caches:
    /// `<bundle-id>.ShipIt` (Squirrel.Mac: Cursor, Slack, Discord…) e
    /// `<app>-updater` (electron-updater: update.zip + pending/). Ficam pra trás
    /// a cada atualização; o app baixa de novo se precisar. Pula as ShipIt
    /// enquanto o processo ShipIt está instalando uma atualização agora.
    private func scanAppUpdaterCaches() -> [CleanTarget] {
        let caches = home.appendingPathComponent("Library/Caches")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: caches, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        let shipItBusy = AppUpdaterCache.shipItRunning()
        var out: [CleanTarget] = []
        for item in items {
            let name = item.lastPathComponent
            guard AppUpdaterCache.matches(name),
                  (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            if shipItBusy && name.hasSuffix(AppUpdaterCache.shipItSuffix) { continue }
            var newest: Date? = nil
            let b = size(of: item, newest: &newest)
            if b > minBytes {
                out.append(CleanTarget(url: item, label: name, detailKey: \.appUpdaterCache,
                                       tier: .safe, bytes: b, lastModified: newest))
            }
        }
        return out
    }

    // MARK: versões antigas (agentes de IA e runtimes)

    /// Entradas de versão em `dir`, pelo nome: subpastas reais e (se
    /// `includeFiles`) binários soltos — o Claude Code guarda um executável por
    /// versão. Symlinks nunca entram (são atalhos pra outra versão).
    private func versionDirs(_ dir: URL, includeFiles: Bool = false) -> [String] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey]
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]
        ) else { return [] }
        return items.compactMap { u in
            guard let v = try? u.resourceValues(forKeys: keys), v.isSymbolicLink != true else { return nil }
            if v.isDirectory == true { return u.lastPathComponent }
            return (includeFiles && v.isRegularFile == true) ? u.lastPathComponent : nil
        }
    }

    /// Tamanho de uma entrada de versão. Arquivo com mais de um hard link não
    /// libera nada ao sair (o conteúdo segue no outro nome): conta 0.
    private func versionEntrySize(_ url: URL, newest: inout Date?) -> Int64 {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return 0 }
        if (st.st_mode & S_IFMT) == S_IFREG {
            newest = Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec))
            return st.st_nlink > 1 ? 0 : Int64(st.st_blocks) * 512
        }
        return size(of: url, newest: &newest)
    }

    /// Nome da versão (pasta direta sob `dir`) para onde o symlink `link` aponta.
    private func versionPointed(by link: URL, under dir: URL) -> String? {
        guard let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) else { return nil }
        let target = URL(fileURLWithPath: dest, relativeTo: link.deletingLastPathComponent())
            .standardizedFileURL.resolvingSymlinksInPath().path
        let base = dir.standardizedFileURL.resolvingSymlinksInPath().path + "/"
        guard target.hasPrefix(base) else { return nil }
        return target.dropFirst(base.count).split(separator: "/").first.map(String.init)
    }

    /// Agentes de IA que guardam uma pasta por versão e só usam a ativa:
    /// Claude Code, Cursor agent (o do terminal e o que o app Cursor instala
    /// dentro dele), Codex. Fica a em uso (pelo symlink ou por um processo
    /// rodando) e a mais nova; sem symlink resolvido não oferece nada (ver DevVersions).
    private func scanAgentVersions() -> [CleanTarget] {
        // O app Cursor instala o próprio agente com HOME nesta pasta (medido em 2026-12-16).
        let cursorApp = "Library/Application Support/Cursor/User/globalStorage/anysphere.cursor-agent-worker/agent-cli"
        let specs: [(label: String, dir: String, links: [String], category: String)] = [
            ("Claude Code", ".local/share/claude/versions", [".local/bin/claude"], "ClaudeCode"),
            ("Cursor Agent", ".local/share/cursor-agent/versions",
             [".local/bin/cursor-agent", ".local/bin/agent"], "CursorAgent"),
            ("Cursor Agent (app)", cursorApp + "/.local/share/cursor-agent/versions",
             [cursorApp + "/.local/bin/cursor-agent", cursorApp + "/.local/bin/agent"], "CursorAgentApp"),
            ("Codex", ".codex/packages/app-server-daemon/releases",
             [".codex/packages/app-server-daemon/current"], "Codex"),
        ]
        // Executáveis rodando agora (só os do usuário são legíveis). Sem essa
        // medida não dá pra saber se uma versão antiga ainda está aberta: não oferece nada.
        guard let pids = DevProcessProbe.allPIDs() else { return [] }
        let running = pids.map(DevProcessProbe.path).filter { !$0.isEmpty }
        var out: [CleanTarget] = []
        for spec in specs {
            let dir = home.appendingPathComponent(spec.dir)
            let installed = versionDirs(dir, includeFiles: true)
            guard installed.count > 1 else { continue }
            var active = Set(spec.links.compactMap { versionPointed(by: home.appendingPathComponent($0), under: dir) })
            // Sessões abertas seguram a versão com que começaram (lock por processo).
            if spec.category == "ClaudeCode" { active.formUnion(claudeCodeLockedVersions()) }
            let runningHere = DevVersions.versionsRunning(
                executables: running, under: dir.standardizedFileURL.resolvingSymlinksInPath().path)
            guard let inUse = DevVersions.agentVersionsToKeep(active: active, running: runningHere,
                                                              installed: installed) else { continue }
            for v in DevVersions.agentVersionsToOffer(installed: installed, inUse: inUse) {
                let url = dir.appendingPathComponent(v)
                var newest: Date? = nil
                let b = versionEntrySize(url, newest: &newest)
                guard b > minBytes else { continue }
                var t = CleanTarget(url: url, label: "\(spec.label) \(v)", detailKey: \.agentOldVersion,
                                    tier: .safe, bytes: b, lastModified: newest)
                t.categoryOverride = spec.category
                out.append(t)
            }
        }
        return out
    }

    /// Versões do Claude Code usadas por sessões vivas: o instalador dele grava
    /// `~/.local/state/claude/locks/<versão>#<pid>.lock` por processo. Processo
    /// vivo (ou sem como decidir) = versão em uso.
    private func claudeCodeLockedVersions() -> Set<String> {
        let dir = home.appendingPathComponent(".local/state/claude/locks")
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        var out = Set<String>()
        for n in names where n.hasSuffix(".lock") {
            let base = String(n.dropLast(".lock".count))
            let parts = base.split(separator: "#", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }   // "<versão>.lock" sem pid: não diz se está vivo
            guard let pid = Int32(parts[1]) else { out.insert(parts[0]); continue }
            if kill(pid, 0) == 0 || errno == EPERM { out.insert(parts[0]) }
        }
        return out
    }

    /// Versões de runtime superadas por uma mais nova da mesma série, em nvm,
    /// mise, pyenv e nas Pythons do uv. A em uso (padrão global) nunca sai.
    /// Tier caution: um projeto pode estar fixado na versão antiga.
    private func scanRuntimeVersions() -> [CleanTarget] {
        let fm = FileManager.default
        // (gerenciador, ferramenta, pasta das versões, versões em uso, profundidade da série)
        var groups: [(manager: String, tool: String, dir: URL, inUse: Set<String>, depth: Int)] = []

        let nvmDir = home.appendingPathComponent(".nvm/versions/node")
        if fm.fileExists(atPath: nvmDir.path) {
            var inUse = Set<String>()
            if let def = try? String(contentsOf: home.appendingPathComponent(".nvm/alias/default"), encoding: .utf8) {
                let v = def.trimmingCharacters(in: .whitespacesAndNewlines)
                inUse.insert(v.hasPrefix("v") ? v : "v" + v)
            }
            groups.append(("nvm", "node", nvmDir, inUse, 1))
        }

        let miseInstalls = home.appendingPathComponent(".local/share/mise/installs")
        if let tools = try? fm.contentsOfDirectory(atPath: miseInstalls.path) {
            let config = (try? String(contentsOf: home.appendingPathComponent(".config/mise/config.toml"),
                                      encoding: .utf8)) ?? ""
            for tool in tools where !tool.hasPrefix(".") {
                let dir = miseInstalls.appendingPathComponent(tool)
                var inUse = Set<String>()
                // Atalhos do mise (latest, lts, 24…) são symlinks: o destino está em uso.
                if let entries = try? fm.contentsOfDirectory(atPath: dir.path) {
                    for e in entries {
                        if let v = versionPointed(by: dir.appendingPathComponent(e), under: dir) { inUse.insert(v) }
                    }
                }
                // Versão fixada no config global: `tool = "x.y.z"`.
                for line in config.split(separator: "\n") {
                    let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                    if parts.count == 2, parts[0] == tool {
                        inUse.insert(parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"'")))
                    }
                }
                // Node: majors são as linhas LTS. Go/Ruby/Rust/Terraform/Java… são
                // "1.x"/"3.x" pra sempre: série por major.minor.
                groups.append(("mise", tool, dir, inUse, tool == "node" ? 1 : 2))
            }
        }

        let pyenvDir = home.appendingPathComponent(".pyenv/versions")
        if fm.fileExists(atPath: pyenvDir.path) {
            let global = (try? String(contentsOf: home.appendingPathComponent(".pyenv/version"), encoding: .utf8)) ?? ""
            var inUse = Set(global.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) })
            if let entries = try? fm.contentsOfDirectory(atPath: pyenvDir.path) {
                for e in entries {
                    let url = pyenvDir.appendingPathComponent(e)
                    // virtualenv do pyenv é symlink pra <base>/envs/<nome>: a base fica.
                    if let v = versionPointed(by: url, under: pyenvDir) { inUse.insert(v) }
                    // Base com virtualenvs dentro nunca é oferecida (apagaria os envs).
                    let envs = url.appendingPathComponent("envs")
                    if let list = try? fm.contentsOfDirectory(atPath: envs.path), !list.isEmpty { inUse.insert(e) }
                }
            }
            groups.append(("pyenv", "python", pyenvDir, inUse, 2))
        }

        let uvPython = home.appendingPathComponent(".local/share/uv/python")
        if fm.fileExists(atPath: uvPython.path) {
            groups.append(("uv", "python", uvPython, [], 2))
        }

        var out: [CleanTarget] = []
        for g in groups {
            let installed = versionDirs(g.dir)
            for (v, newer) in DevVersions.runtimeVersionsToOffer(installed: installed, inUse: g.inUse,
                                                                 seriesDepth: g.depth) {
                let url = g.dir.appendingPathComponent(v)
                var newest: Date? = nil
                let b = size(of: url, newest: &newest)
                guard b > minBytes else { continue }
                var t = CleanTarget(url: url, label: "\(g.tool) \(v) (\(g.manager))",
                                    detailKey: \.runtimeOldVersion,
                                    detailOverride: L10n.runtimeOldVersionDetail(newer: newer),
                                    tier: .caution, bytes: b, lastModified: newest)
                t.categoryOverride = "runtime:\(g.manager):\(g.tool)"
                out.append(t)
            }
        }
        return out
    }

    /// ~/Library/Application Support aberto por app (era um bloco único de
    /// dezenas de GB). Pastas ≥ 500 MB viram itens info; o resto, um item
    /// "outros". Pasta sem app instalado correspondente ganha o aviso de
    /// possível sobra. As nomeadas por bundle-id órfão já saem no
    /// scanOrphanedAppData (caution) e não se repetem aqui.
    private func scanAppSupport() -> [CleanTarget] {
        let root = home.appendingPathComponent("Library/Application Support")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        let apps = installedApps()
        var out: [CleanTarget] = []
        var rest: Int64 = 0
        var leftovers = 0
        var leftoverBytes: Int64 = 0
        for item in items {
            let name = item.lastPathComponent
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let total = size(of: item)
            let orphanByID = name.filter({ $0 == "." }).count >= 2
                && !name.lowercased().hasPrefix("com.apple.") && !apps.ids.contains(name.lowercased())
            if orphanByID { continue }   // já listado pelo scanOrphanedAppData
            // Desconta subpastas que já são item próprio (ex.: Claude/vm_bundles).
            let prefix = "Library/Application Support/\(name)/"
            let nested = Self.librarySpecs.filter { $0.0.hasPrefix(prefix) }
                .reduce(Int64(0)) { $0 + size(of: home.appendingPathComponent($1.0)) }
            let b = max(0, total - nested)
            guard isDir, b >= Self.appSupportItemMinBytes else { rest += b; continue }
            let belongs = DevVersions.belongsToInstalledApp(folder: name, bundleIDs: apps.ids, appNames: apps.names)
            if !belongs { leftovers += 1; leftoverBytes += b }
            var t = CleanTarget(url: item, label: name,
                                detailKey: belongs ? \.appSupportDetail : \.appSupportMaybeLeftover,
                                tier: .info, bytes: b)
            t.categoryOverride = "appsupport:\(name)"
            out.append(t)
        }
        if rest > minBytes {
            var t = CleanTarget(url: root, label: "Application Support", detailKey: \.appSupportRest,
                                tier: .info, bytes: rest)
            t.categoryOverride = "appsupport:other"
            out.append(t)
        }
        Analytics.appSupportBreakdown(items: out.count, leftovers: leftovers, leftoverBytes: leftoverBytes)
        return out
    }
    static let appSupportItemMinBytes: Int64 = 500_000_000

    /// Repo Git acidental na Home. Um `git init/add` errado em ~ passa a rastrear
    /// a casa inteira e incha pra dezenas de GB. Quem versiona dotfiles usa repo
    /// bare fora da home, então um ~/.git normal é quase sempre engano — mas
    /// apagar repo às cegas é perigoso: tier .info (mostra, o app nunca apaga).
    private func scanStrayGit() -> [CleanTarget] {
        let dotgit = home.appendingPathComponent(".git")
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dotgit.path, isDirectory: &isDir),
              isDir.boolValue else { return [] }
        let b = size(of: dotgit)
        guard b > minBytes else { return [] }
        return [CleanTarget(url: dotgit, labelKey: \.strayGitLabel,
                            detailKey: \.strayGitDetail, tier: .info, bytes: b)]
    }

    /// iOS DeviceSupport quebrado por versão. Você acumula vários builds quase
    /// idênticos do mesmo iOS (23F77/81/84…): mantém o mais novo, oferece os
    /// antigos (recriam ao reconectar um device). Com 1 versão, vira bloco único.
    private func scanDeviceSupportVersions() -> [CleanTarget] {
        let root = home.appendingPathComponent("Library/Developer/Xcode/iOS DeviceSupport")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]) else { return [] }
        let versions = items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        guard !versions.isEmpty else { return [] }
        // Mais novo primeiro (por data de modificação).
        let sorted = versions.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
        // 1 versão: é a atual — bloco único (comportamento antigo). >1: descarta o topo.
        let old = sorted.count == 1 ? sorted : Array(sorted.dropFirst())
        var out: [CleanTarget] = []
        for v in old {
            let b = size(of: v)
            if b > minBytes {
                let detail: KeyPath<L, String> = sorted.count == 1 ? \.iosDeviceSupport : \.deviceSupportOld
                out.append(CleanTarget(url: v, label: "iOS DeviceSupport · \(v.lastPathComponent)",
                                       detailKey: detail, tier: .caution, bytes: b))
            }
        }
        return out
    }

    /// Sobras de apps que você não tem mais instalados (ex.: installer do Docker
    /// Desktop quando você usa OrbStack). Curado e conservador: só sinaliza se o
    /// app dono claramente não existe. Tier caution (é dado de app).
    private func scanOrphanedLeftovers() -> [CleanTarget] {
        // (pasta de sobra, apps que provariam que ainda está em uso, detalhe)
        let table: [(String, [String], KeyPath<L, String>)] = [
            ("Library/Application Support/com.docker.install", ["/Applications/Docker.app"], \.orphanLeftover),
        ]
        let fm = FileManager.default
        var out: [CleanTarget] = []
        for (rel, ownerApps, detail) in table {
            let url = home.appendingPathComponent(rel)
            guard fm.fileExists(atPath: url.path) else { continue }
            let stillUsed = ownerApps.contains { fm.fileExists(atPath: $0) }
            guard !stillUsed else { continue }
            let b = size(of: url)
            if b > minBytes {
                out.append(CleanTarget(url: url, label: url.lastPathComponent,
                                       detailKey: detail, tier: .caution, bytes: b))
            }
        }
        return out
    }

    /// Repos com .git inchado (pack gigante / binário no histórico) sob
    /// ~/Development. Advisory (info): apagar .git perde história — sugere git gc.
    private func scanGitBloat() -> [CleanTarget] {
        let dev = home.appendingPathComponent("Development")
        let bloatThreshold: Int64 = 1_000_000_000      // .git ≥ 1 GB = inchado
        let reclaimThreshold: Int64 = 100_000_000      // ≥ 100 MB recuperável = vale rodar gc
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dev, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        var out: [CleanTarget] = []
        for proj in items {
            let isDir = (try? proj.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { continue }
            let objects = proj.appendingPathComponent(".git/objects")
            guard FileManager.default.fileExists(atPath: objects.path) else { continue }
            // Tamanhos pelo próprio git (metadados, sem varrer arquivo por arquivo).
            let c = gitCountObjects(proj)
            let total = c.loose + c.pack + c.garbage
            guard total >= bloatThreshold else { continue }
            // Estimativa CONSERVADORA do que o gc realmente libera: `git gc`
            // EMPACOTA os objetos soltos (não deleta) — só ganha o delta da
            // compressão. Testado: 9,8MB soltos -> pack de 9,8MB (liberou ~0).
            // Garbage é removido de fato; soltos rendem ~metade na prática
            // (fonte comprime bem, binário ~nada). O liberado real é medido no gc.
            let reclaimable = c.garbage + c.loose / 2
            if reclaimable >= reclaimThreshold {
                // Tem o que recompactar: vira AÇÃO segura (roda git gc, não Lixeira).
                out.append(CleanTarget(url: proj,
                                       label: "\(proj.lastPathComponent)/.git",
                                       detailKey: \.gitGC, tier: .safe, bytes: reclaimable, isGitGC: true))
            } else {
                // Já está bem empacotado: só informa (revela no Finder), não promete espaço.
                out.append(CleanTarget(url: proj.appendingPathComponent(".git"),
                                       label: "\(proj.lastPathComponent)/.git",
                                       detailKey: \.gitBloat, tier: .info, bytes: total))
            }
        }
        return out
    }

    /// Worktrees git ligadas a repos sob ~/Development, incluindo as que agentes
    /// criam em `.claude/worktrees`. Cada uma é um checkout inteiro (dá GBs) e
    /// costuma ficar esquecida.
    /// Só vira ação (🟡, `git worktree remove` sem --force) quando é seguro:
    /// não travada, com branch e `git status` vazio (inclusive arquivos novos).
    /// O resto fica informativo, com o motivo.
    private func scanWorktrees() -> [CleanTarget] {
        let dev = home.appendingPathComponent("Development")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dev, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        struct Linked { let url: URL; let repo: URL; let branch: String?; let locked: Bool }
        var linked: [Linked] = []
        var orphans: [(repo: URL, count: Int)] = []
        for repo in items {
            // Só repo com worktree ligada tem .git/worktrees: pré-checagem barata
            // antes de pagar um processo git por repo.
            guard FileManager.default.fileExists(atPath: repo.appendingPathComponent(".git/worktrees").path),
                  let out = runGit(["-C", repo.path, "worktree", "list", "--porcelain"]) else { continue }
            var prunable = 0
            // Blocos separados por linha em branco; o 1º é sempre o checkout principal.
            for block in out.components(separatedBy: "\n\n").dropFirst() {
                var path: String?, branch: String?, locked = false, isPrunable = false
                for line in block.split(whereSeparator: \.isNewline) {
                    if line.hasPrefix("worktree ") { path = String(line.dropFirst("worktree ".count)) }
                    else if line.hasPrefix("branch ") {
                        branch = String(line.dropFirst("branch ".count))
                            .replacingOccurrences(of: "refs/heads/", with: "")
                    }
                    else if line.hasPrefix("locked") { locked = true }
                    else if line.hasPrefix("prunable") { isPrunable = true }
                }
                // prunable = a pasta já não existe: sobra só o registro (0 byte).
                if isPrunable { prunable += 1; continue }
                guard let path, FileManager.default.fileExists(atPath: path) else { continue }
                linked.append(Linked(url: URL(fileURLWithPath: path), repo: repo, branch: branch, locked: locked))
            }
            if prunable > 0 { orphans.append((repo, prunable)) }
        }
        // Dimensionar é o caro (cada worktree é um checkout com milhares de
        // arquivos): em paralelo, um índice por iteração, sem lock.
        let toSize = linked
        var sized = [CleanTarget?](repeating: nil, count: toSize.count)
        sized.withUnsafeMutableBufferPointer { buf in
            DispatchQueue.concurrentPerform(iterations: toSize.count) { i in
                let w = toSize[i]
                var newest: Date? = nil
                let b = size(of: w.url, newest: &newest)
                guard b > minBytes else { return }
                buf[i] = classifyWorktree(w.url, repo: w.repo, branch: w.branch, locked: w.locked,
                                          bytes: b, newest: newest)
            }
        }
        var out = sized.compactMap { $0 }
        for o in orphans {
            out.append(CleanTarget(url: o.repo,
                                   label: L10n.worktreeOrphansLabel(repo: o.repo.lastPathComponent, n: o.count),
                                   detailKey: \.worktreePruneDetail, tier: .caution, bytes: 0,
                                   isWorktree: true, worktreeRepo: o.repo, worktreePrune: true))
        }
        return out
    }

    /// Pasta grande ignorada pelo git, que não é build conhecido, dentro da
    /// worktree: remover levaria sem Lixeira. Devolve o motivo, já em texto; nil =
    /// nada grande. Se o git não responde, é motivo também (falha fechado).
    static func ignoredDataPending(_ wt: URL, minBytes: Int64 = gitIgnoredMinBytes) -> String? {
        guard let dirs = ignoredDirectories(in: wt) else { return L10n.worktreeUnknown }
        for d in gitIgnoredCandidates(dirs, excluded: []) {
            var newest: Date? = nil
            let b = size(of: d, newest: &newest)
            if b >= minBytes { return L10n.worktreeIgnoredPending(String(d.path.dropFirst(wt.path.count + 1)), size: fmt(b)) }
        }
        return nil
    }

    /// Decide se a worktree vira ação (🟡) ou fica informativa, com o motivo.
    private func classifyWorktree(_ wt: URL, repo: URL, branch: String?, locked: Bool,
                                  bytes: Int64, newest: Date?) -> CleanTarget {
        let label = "\(repo.lastPathComponent) ⎇ \(branch ?? "HEAD")"
        let local = runGit(["-C", wt.path, "rev-list", "--count", "HEAD", "--not", "--remotes"])
            .flatMap { Int($0) }
        func info(_ key: KeyPath<L, String>, unsaved: Bool = false, pending: String? = nil) -> CleanTarget {
            CleanTarget(url: wt, label: label, detailKey: key, tier: .info, bytes: bytes,
                        lastModified: newest, unsavedWork: unsaved, isWorktree: true,
                        worktreeLocalCommits: local, worktreePending: pending)
        }
        if locked { return info(\.worktreeLocked) }
        // HEAD solto: commits feitos aqui não estão em branch nenhuma e poderiam
        // se perder ao remover. Não oferece.
        guard let branch else { return info(\.worktreeDetached) }
        // Inclui arquivos novos: o `git worktree remove` também recusa por eles.
        let status = runGitResult(["-C", wt.path, "status", "--porcelain"])
        guard status.ok else { return info(\.worktreeUnknown) }
        guard status.out.isEmpty else {
            // Mostra o que trava: 1º item do `git status` (+ quantos mais).
            let lines = status.out.split(whereSeparator: \.isNewline)
            let first = lines.first.map(String.init) ?? ""
            let isNew = first.hasPrefix("??")
            let path = first.count > 3 ? String(first.dropFirst(3)) : first
            return info(\.worktreeDirty, unsaved: true,
                        pending: L10n.worktreePending(path, isNew: isNew, more: lines.count - 1))
        }
        // `git status` não mostra o ignorado, e o `worktree remove` o apaga de vez.
        if let data = Self.ignoredDataPending(wt) { return info(\.worktreeIgnoredData, pending: data) }
        return CleanTarget(url: wt, label: label, detailKey: \.worktreeRemovable, tier: .caution,
                           bytes: bytes, lastModified: newest, isWorktree: true,
                           worktreeRepo: repo, worktreeBranch: branch, worktreeLocalCommits: local)
    }

    /// Maiores arquivos INDIVIDUAIS (não pastas) nas pastas de usuário — o culpado
    /// costuma ser UM arquivo (um .mp4, um .dmg), não a pasta. Tier info: o app não
    /// apaga arquivo pessoal, só revela no Finder.
    private func scanBigFiles() -> [CleanTarget] {
        let roots = ["Downloads", "Desktop", "Documents", "Movies"].map { home.appendingPathComponent($0) }
        let threshold: Int64 = 300_000_000
        let now = Date()
        // (url, bytes, parado): "parado" = não modificado há 180+ dias. Grande +
        // parado + insubstituível = candidato a mover pro SSD externo (a lente de
        // offload). O app NUNCA move — só sinaliza e revela no Finder.
        var files: [(URL, Int64, Bool)] = []
        for root in roots {
            guard let en = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]) else { continue }
            for case let f as URL in en {
                let v = try? f.resourceValues(forKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentModificationDateKey])
                guard v?.isRegularFile == true else { continue }
                let b = Int64(v?.totalFileAllocatedSize ?? 0)
                guard b >= threshold else { continue }
                let stale = (v?.contentModificationDate).map { now.timeIntervalSince($0) > 180 * 86_400 } ?? false
                files.append((f, b, stale))
            }
        }
        return files.sorted { $0.1 > $1.1 }.prefix(15).map {
            CleanTarget(url: $0.0, label: $0.0.lastPathComponent,
                        detailKey: $0.2 ? \.offloadDetail : \.bigFileDetail, tier: .info, bytes: $0.1)
        }
    }

    /// Bundle IDs dos apps instalados (lê CFBundleIdentifier dos .app). Base pra
    /// achar dados órfãos: pasta nomeada por bundle-id cujo app não existe mais.
    private func installedBundleIDs() -> Set<String> {
        installedApps().ids
    }

    /// Bundle IDs (minúsculos) e nomes dos .app instalados.
    private func installedApps() -> (ids: Set<String>, names: Set<String>) {
        let fm = FileManager.default
        let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications",
                    home.appendingPathComponent("Applications").path]
        var ids = Set<String>()
        var names = Set<String>()
        for dir in dirs {
            guard let apps = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for app in apps where app.hasSuffix(".app") {
                names.insert((app as NSString).deletingPathExtension)
                if let d = NSDictionary(contentsOfFile: "\(dir)/\(app)/Contents/Info.plist"),
                   let id = d["CFBundleIdentifier"] as? String {
                    ids.insert(id.lowercased())
                }
            }
        }
        return (ids, names)
    }

    /// Dados de apps que você não tem mais instalados: pastas em Containers e
    /// Application Support nomeadas por bundle-id (com.foo.bar) cujo app sumiu.
    /// Conservador — só nomes reverse-DNS, pula com.apple.*, tier caution (Lixeira).
    private func scanOrphanedAppData() -> [CleanTarget] {
        let installed = installedBundleIDs()
        let fm = FileManager.default
        var out: [CleanTarget] = []
        for rel in ["Library/Containers", "Library/Application Support"] {
            let root = home.appendingPathComponent(rel)
            // Containers são sandbox protegido pelo macOS: trashItem retorna
            // permission-denied. Não oferecemos pra deletar — mostramos como
            // info (revela no Finder pra remoção manual). Application Support
            // órfão é do usuário e vai pra Lixeira normalmente.
            let isContainer = rel.hasSuffix("Containers")
            guard let items = try? fm.contentsOfDirectory(
                at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
            ) else { continue }
            for item in items {
                let name = item.lastPathComponent
                // Só nomes que parecem bundle-id (2+ pontos). Nomes simples como
                // "Google"/"Steam" não entram — evita falso-positivo de app vivo.
                guard name.filter({ $0 == "." }).count >= 2,
                      !name.lowercased().hasPrefix("com.apple."),
                      !installed.contains(name.lowercased()) else { continue }
                let b = size(of: item)
                if b > minBytes {
                    out.append(CleanTarget(url: item, label: name,
                                           detailKey: isContainer ? \.orphanContainer : \.orphanAppData,
                                           tier: isContainer ? .info : .caution, bytes: b))
                }
            }
        }
        return out
    }

    /// Discos de máquinas virtuais (Parallels/VMware/UTM) — 20–100 GB fáceis, e
    /// invisíveis pros cleaners comuns. Tier info: dado seu, revela no Finder.
    private func scanVMDisks() -> [CleanTarget] {
        let specs: [(String, String)] = [
            ("Parallels", "Parallels VMs"),
            ("Documents/Parallels", "Parallels VMs"),
            ("Virtual Machines.localized", "VMware VMs"),
            ("Library/Containers/com.utmapp.UTM/Data/Documents", "UTM VMs"),
        ]
        var out: [CleanTarget] = []
        for (rel, label) in specs {
            let url = home.appendingPathComponent(rel)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let b = size(of: url)
            if b > minBytes {
                out.append(CleanTarget(url: url, label: label, detailKey: \.vmDisk, tier: .info, bytes: b))
            }
        }
        return out
    }

    /// Lixeira: mover pra Lixeira não libera espaço até esvaziar. Surface com
    /// botão dedicado (o app até explica isso) — fecha o ciclo do delete-to-trash.
    private func scanTrash() -> [CleanTarget] {
        let trash = home.appendingPathComponent(".Trash")
        let b = size(of: trash)
        guard b > minBytes else { return [] }
        return [CleanTarget(url: trash, labelKey: \.trashLabel,
                            detailKey: \.trashDetail, tier: .info, bytes: b)]
    }

    /// 🥇 Detecção de crescimento: compara a paisagem atual (por categoria) com o
    /// snapshot mais antigo (≥1 dia) e avisa o que APARECEU grande ou CRESCEU — o
    /// que enche o disco em silêncio. Grava o snapshot novo a cada passada.
    /// Categoria com UM item: o aviso vira selo nesse item (`notes`, por caminho),
    /// em vez de uma 2ª linha pra mesma pasta. Categoria com VÁRIOS itens
    /// (DerivedData por projeto, worktrees): não há uma linha que represente a
    /// soma, então o aviso fica numa linha própria (`standalone`) que diz isso.
    private func growthAlerts(from found: [CleanTarget]) -> (standalone: [CleanTarget], notes: [String: String]) {
        let now = Date().timeIntervalSince1970
        var current: [String: Int64] = [:]
        var repURL: [String: URL] = [:]
        var repBytes: [String: Int64] = [:]
        var itemCount: [String: Int] = [:]
        // Observadas têm o selo próprio; ignoradas pelo git são uma por pasta de
        // usuário, e somadas numa categoria só dariam um alerta sem dono.
        for t in found where t.tier != .watched && !t.isGitIgnored {
            current[t.category, default: 0] += t.bytes
            itemCount[t.category, default: 0] += 1
            if t.bytes > (repBytes[t.category] ?? 0) { repBytes[t.category] = t.bytes; repURL[t.category] = t.url }
        }
        defer { SizeLog.record(current, now: now) }
        guard let base = SizeLog.baseline(now: now, minAgeDays: 1) else { return ([], [:]) }
        let days = max(1, Int((now - base.ts) / 86_400))
        let newBig: Int64 = 3_000_000_000, grew: Int64 = 3_000_000_000
        var out: [CleanTarget] = []
        var notes: [String: String] = [:]
        for (cat, cur) in current where cur >= minBytes {
            // Categoria que a medição de referência ainda não sabia medir: não é
            // crescimento, é o app enxergando algo pela 1ª vez. Sem alerta.
            if let key = SizeLog.versionKey(cat), !base.measures.contains(key) { continue }
            let name = SizeLog.displayName(cat)
            let label: String?
            if base.cats[cat] == nil {
                label = cur >= newBig ? L10n.growthNew(name: name, size: fmt(cur)) : nil
            } else if let p = base.cats[cat], cur - p >= grew {
                label = L10n.growthGrew(name: name, size: fmt(cur - p), days: days)
            } else {
                label = nil
            }
            if let label = label {
                // Personalização (determinística, offline): se o usuário já
                // limpou esta categoria várias vezes, o alerta vira acionável e
                // tranquilizador ("você já limpou isto N× — costuma ser seguro").
                let cleaned = Affinity.cleanCount(category: cat)
                let note = cleaned >= Self.familiarThreshold ? L10n.growthCleanedBefore(n: cleaned) : nil
                let n = itemCount[cat] ?? 0
                if n == 1, let url = repURL[cat] {
                    // Um item só: selo nele, com o tamanho real continuando na linha.
                    let badge = base.cats[cat].map { L10n.growthBadgeGrew(size: fmt(cur - $0), days: days) }
                        ?? L10n.growthBadgeNew
                    notes[url.path] = [badge, note].compactMap { $0 }.joined(separator: " ")
                } else {
                    // Soma de vários itens: linha própria, dizendo que é a soma.
                    let across = L10n.growthAcross(n: n, total: fmt(cur))
                    out.append(CleanTarget(url: repURL[cat] ?? home, label: label,
                                           detailKey: \.growthDetail,
                                           detailOverride: [across, note].compactMap { $0 }.joined(separator: " "),
                                           tier: .info, bytes: base.cats[cat].map { cur - $0 } ?? cur))
                }
            }
        }
        return (out.sorted { $0.bytes > $1.bytes }, notes)
    }

    /// Tier informativo (só leitura): pastas grandes que o app NÃO apaga, mas
    /// mostra pra você saber onde o espaço está e agir manualmente.
    private func scanInfo() -> [CleanTarget] {
        let specs: [(String, String, KeyPath<L, String>)] = [
            ("Library/Developer/CoreSimulator", "CoreSimulator", \.coreSimulatorDetail),
            ("Downloads", "Downloads", \.downloadsDetail),
            ("Documents", "Documents", \.documentsDetail),
            ("Desktop", "Desktop", \.desktopDetail),
        ]
        var out: [CleanTarget] = []
        for (rel, label, detail) in specs {
            let url = home.appendingPathComponent(rel)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let b = size(of: url)
            if b > minBytes {
                out.append(CleanTarget(url: url, label: label, detailKey: detail, tier: .info, bytes: b))
            }
        }

        // Espaço "purgeable" (snapshots do Time Machine, caches do sistema):
        // a diferença entre a capacidade que o macOS LIBERARIA sob demanda
        // (volumeAvailableCapacityForImportantUsage) e o livre real (statfs).
        // Explica o clássico "apaguei X GB e o Finder não mostra". URL fresca
        // a cada scan — resourceValues cacheia por instância de URL.
        let volume = URL(fileURLWithPath: NSHomeDirectory())
        if let important = (try? volume.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage {
            let (free, _) = diskSpace()
            let purgeable = important - free
            let snapshots = localSnapshotDates()
            Analytics.localSnapshots(count: snapshots.count, oldest: snapshots.min())
            if purgeable > minBytes {
                // Com snapshots, o detalhe diz quantos e desde quando (o macOS às
                // vezes não os purga sozinho; o botão de thinning resolve).
                let note = snapshots.min().map {
                    L10n.snapshotsNote(count: snapshots.count, oldest: relativeAge($0))
                }
                out.append(CleanTarget(url: home, labelKey: \.purgeableLabel,
                                       detailKey: \.purgeableDetail,
                                       detailOverride: note.map { "\(L10n.purgeableDetail) \($0)" },
                                       tier: .info, bytes: purgeable,
                                       canThinSnapshots: !snapshots.isEmpty))
            }
        }
        return out
    }

    /// Docker/OrbStack: mede o recuperável real via engine (não o disk image).
    /// Tier caution porque prune é irreversível e não passa pela Lixeira.
    /// Estado do engine no último scan (telemetria "off" = valor não recuperado).
    private(set) var lastDockerState = "absent"

    private func scanDocker() -> [CleanTarget] {
        switch DockerEngine.probe() {
        case .absent:
            lastDockerState = "absent"
            return []
        case .running(let reclaimable, let image):
            lastDockerState = "running"
            guard reclaimable > minBytes else { return [] }
            let url = image ?? DockerEngine.binary() ?? home
            return [CleanTarget(url: url, labelKey: \.dockerLabel, detailKey: \.dockerDetail,
                                tier: .caution, bytes: reclaimable, isDocker: true)]
        case .stopped(let bytes, let image):
            lastDockerState = "off"
            guard bytes > minBytes, let image = image else { return [] }
            return [CleanTarget(url: image, labelKey: \.dockerStoppedLabel,
                                detailKey: \.dockerStoppedDetail, tier: .info, bytes: bytes)]
        }
    }

    /// TIER 1 — toolchains que o user TEM (existência de marcadores, sem tamanho).
    /// Genérico, nunca caminho/projeto. Roda só com analytics ligado.
    private func detectedEcosystems() -> [String] {
        let fm = FileManager.default
        let markers: [(String, String)] = [
            ("Xcode", "Library/Developer/Xcode"), ("node", ".npm"), ("Bun", ".bun"),
            ("Cargo", ".cargo"), ("Go", "go/pkg"), ("Gradle", ".gradle"),
            ("Maven", ".m2"), ("CocoaPods", ".cocoapods"), ("Flutter", ".pub-cache"),
            ("Android", "Library/Android"), ("Ollama", ".ollama"),
            ("HuggingFace", ".cache/huggingface"), ("LMStudio", ".lmstudio"),
            ("JetBrains", "Library/Caches/JetBrains"), ("VSCode", "Library/Application Support/Code"),
            ("Homebrew", "Library/Caches/Homebrew"),
        ]
        var found = markers.filter { fm.fileExists(atPath: home.appendingPathComponent($1).path) }
            .map { $0.0 }
        if lastDockerState != "absent" { found.append("Docker") }
        return found
    }

    /// TIER 1 — caches grandes em ~/Library/Caches que não reconhecemos.
    /// Subpastas grandes (≥500MB) fora da lista de alvos conhecidos. Base da
    /// métrica (count+GB + nome da pasta por item) e dos itens info na tela.
    private func unrecognizedCacheDirs() -> [(url: URL, bytes: Int64)] {
        let caches = home.appendingPathComponent("Library/Caches")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: caches, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        let known = Self.recognizedCacheNames
        var out: [(url: URL, bytes: Int64)] = []
        for item in items {
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir, !known.contains(item.lastPathComponent),
                  !AppUpdaterCache.matches(item.lastPathComponent) else { continue }
            let b = size(of: item)
            if b >= 500_000_000 { out.append((item, b)) }
        }
        return out
    }


    /// Mostra os caches grandes não-reconhecidos como itens info (revela no
    /// Finder). Turns os "246 GB invisíveis" da métrica em valor que o usuário
    /// captura sozinho. O nome da pasta vai pro analytics (cacheUnrecognizedItems)
    /// pra saber quais caches o app deve passar a reconhecer.
    private func scanUnrecognizedCaches() -> [CleanTarget] {
        unrecognizedCacheDirs().map {
            CleanTarget(url: $0.url, label: $0.url.lastPathComponent,
                        detailKey: \.unrecognizedCache, tier: .info, bytes: $0.bytes)
        }
    }

    // MARK: auto-clean

    /// Dispara o ciclo se estiver habilitado e "vencido". Xcode-quit e disco
    /// baixo rodam no máx 1x/h; diário/semanal seguem o intervalo. Marca a
    /// tentativa mesmo abaixo do piso, pra não re-escanear em loop.
    func autoCleanIfDue(fromXcodeQuit: Bool) {
        let d = UserDefaults.standard
        guard d.bool(forKey: Prefs.autoCleanEnabled) else { return }
        let trigger = d.string(forKey: Prefs.autoCleanTrigger) ?? "daily"
        let elapsed = Date().timeIntervalSince1970 - d.double(forKey: Prefs.autoCleanLastRun)
        if fromXcodeQuit {
            guard trigger == "xcode", elapsed >= 3_600 else { return }
        } else {
            switch trigger {
            case "daily", "endofday":
                // "No fim do dia": preferido de noite (>=18h), mas nunca deixa
                // passar um dia inteiro se o Mac não esteve ligado à noite.
                guard elapsed >= 3_600 else { return }
                let hour = Calendar.current.component(.hour, from: Date())
                guard hour >= 18 || elapsed >= 86_400 else { return }
            case "startofday":
                // "No começo do dia": de manhã (6h–12h), mesmo fallback de 24h.
                guard elapsed >= 3_600 else { return }
                let hour = Calendar.current.component(.hour, from: Date())
                guard (hour >= 6 && hour < 12) || elapsed >= 86_400 else { return }
            case "weekly": guard elapsed >= 604_800 else { return }
            case "lowdisk":
                // statfs é barato; checa direto se cruzou o limite do aviso.
                guard elapsed >= 3_600 else { return }
                let (free, total) = diskSpace()
                guard total > 0, Double(free) / Double(total) < notifyThreshold else { return }
            default: return // "xcode" só dispara pelo observer
            }
        }
        pendingAutoClean = true
        scan(trigger: "autoclean")
    }

    /// Regras de confiança do auto-clean, mais duras que a limpeza manual:
    /// só 🟢 seguros; artifacts de ~/Development só no escopo "all" e ainda
    /// assim apenas de projetos parados 90+ dias (projeto ativo nunca);
    /// SEMPRE Lixeira (ignora o toggle permanente); e só acima do piso.
    /// Exceção opt-in: worktrees paradas (regras próprias abaixo).
    private func performAutoClean() {
        let d = UserDefaults.standard
        let scope = d.string(forKey: Prefs.autoCleanScope) ?? "all"
        let floor = (d.object(forKey: Prefs.autoCleanMinBytes) as? Int) ?? Prefs.autoCleanMinBytesDefault
        let devRoots = DevRoots.existing(home: home)
        // Lidas agora, não no scan: o usuário pode ter tirado uma pasta no meio.
        let excludedFolders = DevRoots.excludedPaths(d)
        let watched = WatchedFolders.paths()
        let cleanable = targets.filter { t in
            guard !WatchedFolders.blocksAutomatic(t, watched: watched) else { return false }
            guard t.tier == .safe, !t.isDocker, !t.isGitGC, !t.isWorktree else { return false }
            // Sobra de build/teste no /tmp custa refazer: fora do escopo "só caches".
            if t.isTemp { return scope != "caches" }
            let isStaleProject = (t.staleDays ?? 0) >= Prefs.staleThresholdDays
            if t.isProjectArtifact || DevRoots.contains(t.url.path, roots: devRoots) {
                // Artifacts dentro do projeto (node_modules, .build…): só de
                // projetos parados, e nunca no escopo mais conservador.
                // Nunca de pasta tirada da busca, nem o que o usuário ainda não
                // viu na lista: uma pasta de projetos detectada na 1.19.0 não é
                // limpa sozinha antes de ele olhar.
                if DevRoots.isUnderExcluded(t.url.path, excludedFolders) || isNew(t) { return false }
                return scope != "caches" && isStaleProject
            }
            if t.url.path.contains("/Xcode/DerivedData/") {
                // DerivedData de projeto ativo custa rebuild: só no "max".
                return isStaleProject || scope == "max"
            }
            return true // caches de ferramentas: re-baixam sob demanda
        }
        // Worktrees: só com o opt-in próprio, e mais duro que o manual — parada
        // há N dias E branch inteira no remoto (nenhum commit só local). Sai pelo
        // `git worktree remove` sem --force (não Lixeira); a branch fica no repo.
        // Os registros órfãos (pasta já apagada) vão junto: só metadado.
        let days = worktreeIdleDays
        let worktrees = d.bool(forKey: Prefs.autoCleanWorktrees)
            ? targets.filter { t in
                guard t.isWorktree, t.tier == .caution,
                      !WatchedFolders.blocksAutomatic(t, watched: watched) else { return false }
                return t.worktreePrune || (t.isIdleWorktree(days: days) && t.worktreeLocalCommits == 0)
            }
            : []
        let eligible = cleanable + worktrees
        let total = eligible.reduce(Int64(0)) { $0 + $1.bytes }
        d.set(Date().timeIntervalSince1970, forKey: Prefs.autoCleanLastRun)
        guard total >= Int64(floor) else { return }

        // Resumo + histórico (últimas 10) pra UI dar visibilidade do que
        // o app fez sozinho.
        d.set(Date().timeIntervalSince1970, forKey: Prefs.autoCleanLastCleanTs)
        d.set(Double(total), forKey: Prefs.autoCleanLastBytes)
        d.set(eligible.count, forKey: Prefs.autoCleanLastCount)
        var hist = d.array(forKey: Prefs.autoCleanHistory) as? [[String: Double]] ?? []
        hist.insert(["ts": Date().timeIntervalSince1970,
                     "bytes": Double(total),
                     "count": Double(eligible.count)], at: 0)
        d.set(Array(hist.prefix(10)), forKey: Prefs.autoCleanHistory)

        Analytics.autoCleanRan(trigger: d.string(forKey: Prefs.autoCleanTrigger) ?? "daily",
                               scope: scope, freedBytes: total, itemCount: eligible.count)
        notifyAutoClean(freed: total, count: eligible.count)
        delete(eligible, permanently: false, source: .auto)
    }

    private func notifyAutoClean(freed: Int64, count: Int) {
        let content = UNMutableNotificationContent()
        content.title = L10n.autoCleanNotifTitle
        content.body = L10n.autoCleanNotifBody(size: fmt(freed), count: count)
        let req = UNNotificationRequest(identifier: "harbofly.autoclean", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
        Analytics.notification("autoclean", "sent")
    }

    // MARK: simuladores antigos

    /// Apaga simuladores de runtimes antigos (indisponíveis pro Xcode atual)
    /// via `xcrun simctl delete unavailable`. Irreversível (não passa pela
    /// Lixeira) — a UI pede confirmação em dois cliques. Re-escaneia ao fim.
    func deleteUnavailableSimulators() {
        Analytics.confirm("sims_unavailable", "accepted")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Conta os indisponíveis PRIMEIRO: o comando só apaga simuladores de
            // runtimes sumidos (órfãos). Se não há nenhum, ele roda mas libera
            // zero — então damos feedback ("nenhum encontrado") em vez de parecer
            // quebrado. Os simuladores DISPONÍVEIS (o grosso do espaço) não são
            // tocados: isso se gerencia no Xcode, e por isso é tier informativo.
            let count = self?.unavailableSimulatorCount() ?? 0
            var freed: Int64 = 0
            if count > 0 {
                let before = self?.simulatorDevicesBytes() ?? 0
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
                p.arguments = ["simctl", "delete", "unavailable"]
                p.standardOutput = Pipe()
                p.standardError = Pipe()
                try? p.run()
                p.waitUntilExit()
                freed = max(0, before - (self?.simulatorDevicesBytes() ?? before))
            }
            let freedFinal = freed
            DispatchQueue.main.async {
                CleanLog.record(bytes: freedFinal, count: count, byCategory: ["simulators": freedFinal], source: .simulators)
                self?.simDeleteDone = count
                if count > 0 { self?.scan() }
            }
        }
    }

    /// Nº de simuladores de runtimes indisponíveis (o que o comando apagaria).
    private func unavailableSimulatorCount() -> Int {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        p.arguments = ["simctl", "list", "devices", "unavailable", "-j"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return 0 }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let devices = json["devices"] as? [String: [[String: Any]]] else { return 0 }
        return devices.values.reduce(0) { $0 + $1.count }
    }

    /// Apaga runtimes de simulador (imagens de disco de iOS/etc) não usados há 30+
    /// dias via `simctl runtime delete --notUsedSinceDays 30`. Seguro: nunca toca
    /// no runtime em uso. Conta antes com `--dry-run` pra dar feedback honesto.
    func deleteUnusedRuntimes() {
        Analytics.confirm("runtimes_unused", "accepted")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Conta com dry-run só pro feedback; o delete real roda sempre (é
            // seguro — só apaga runtime parado 30+ dias) pra um parse falho do
            // dry-run nunca bloquear a limpeza. O rescan reflete o que sobrou.
            let n = self?.unusedRuntimeCount() ?? 0
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            p.arguments = ["simctl", "runtime", "delete", "--notUsedSinceDays", "30"]
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            try? p.run()
            p.waitUntilExit()
            DispatchQueue.main.async {
                self?.runtimeDeleteDone = n
                self?.scan()
            }
        }
    }

    /// Quantos runtimes o `--notUsedSinceDays 30` apagaria (via `--dry-run`).
    private func unusedRuntimeCount() -> Int {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        p.arguments = ["simctl", "runtime", "delete", "--notUsedSinceDays", "30", "--dry-run"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return 0 }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(data: data, encoding: .utf8) ?? ""
        // O dry-run lista uma imagem por linha; conta linhas com um UUID/identificador.
        return text.split(separator: "\n").filter { $0.contains("—") || $0.contains(" (") || $0.contains("iOS") || $0.contains("watchOS") || $0.contains("tvOS") }.count
    }

    /// Lista simuladores e runtimes pro painel da UI. Assíncrono; publica em
    /// `simulators` e `simRuntimes`.
    func loadSimulators() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let sims = self?.collectSimulators() ?? []
            let runtimes = self?.collectRuntimes() ?? []
            DispatchQueue.main.async {
                self?.simulators = sims
                self?.simRuntimes = runtimes
                let never = runtimes.filter { $0.lastUsed == nil }
                Analytics.simRuntimesSeen(count: runtimes.count, neverUsed: never.count,
                                          deletable: runtimes.filter(\.deletable).count,
                                          bytes: runtimes.reduce(0) { $0 + $1.bytes },
                                          neverUsedBytes: never.reduce(0) { $0 + $1.bytes })
            }
        }
    }

    /// Roda `xcrun simctl <args>` e devolve o JSON (nil se falhar).
    private func simctlJSON(_ args: [String]) -> [String: Any]? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        p.arguments = ["simctl"] + args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// runtimeIdentifier -> nome de exibição. Usa o nome oficial do simctl
    /// ("iOS 27.2"); variantes de hardware têm o MESMO nome, então o sufixo do
    /// identificador vira qualificador: "...iOS-27-2-iPhone19-4" -> "iOS 27.2 (iPhone19,4)".
    private func runtimeDisplayNames() -> [String: String] {
        guard let list = simctlJSON(["list", "runtimes", "-j"])?["runtimes"] as? [[String: Any]] else { return [:] }
        var names: [String: String] = [:]
        for r in list {
            guard let ident = r["identifier"] as? String, let name = r["name"] as? String else { continue }
            let comp = ident.split(separator: ".").last.map(String.init) ?? ident
            let prefix = name.replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: ".", with: "-")
            var qualifier = comp.hasPrefix(prefix) ? String(comp.dropFirst(prefix.count)) : ""
            if qualifier.hasPrefix("-") { qualifier.removeFirst() }
            if let dash = qualifier.lastIndex(of: "-") { qualifier.replaceSubrange(dash...dash, with: ",") }
            names[ident] = qualifier.isEmpty ? name : "\(name) (\(qualifier))"
        }
        return names
    }

    private func collectRuntimes() -> [SimRuntime] {
        guard let images = simctlJSON(["runtime", "list", "-j"]) as? [String: [String: Any]] else { return [] }
        let names = runtimeDisplayNames()
        // Quantos simuladores dependem de cada runtime, e se algum está ligado.
        var devCount: [String: Int] = [:], booted = Set<String>()
        if let devices = simctlJSON(["list", "devices", "-j"])?["devices"] as? [String: [[String: Any]]] {
            for (rt, list) in devices {
                devCount[rt] = list.count
                if list.contains(where: { ($0["state"] as? String) == "Booted" }) { booted.insert(rt) }
            }
        }
        let iso = ISO8601DateFormatter()
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var out: [SimRuntime] = []
        for (key, r) in images {
            let rtID = r["runtimeIdentifier"] as? String ?? ""
            let id = r["identifier"] as? String ?? key
            let used = (r["lastUsedAt"] as? String).flatMap { isoFrac.date(from: $0) ?? iso.date(from: $0) }
            out.append(SimRuntime(id: id, name: names[rtID] ?? prettyRuntime(rtID),
                                  bytes: Int64(r["sizeBytes"] as? Int ?? 0),
                                  lastUsed: used,
                                  deletable: r["deletable"] as? Bool ?? false,
                                  deviceCount: devCount[rtID] ?? 0,
                                  inUse: booted.contains(rtID)))
        }
        return out.sorted { $0.bytes > $1.bytes }
    }

    /// Apaga runtimes específicos via `simctl runtime delete <id>`, um por um.
    /// Irreversível (a UI confirma em dois cliques). Conta como apagado só se
    /// o runtime sumiu da lista ou entrou em remoção — não basta o exit code.
    func deleteRuntimes(_ ids: [String]) {
        Analytics.confirm("runtimes", "accepted")
        guard !ids.isEmpty else { return }
        // Tamanho e "nunca usado" lidos ANTES (depois o runtime some da lista).
        let before = Dictionary(uniqueKeysWithValues: simRuntimes.map { ($0.id, $0) })
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var ok = 0, failed = 0
            var freed: Int64 = 0, neverUsed = 0
            var reason: String? = nil
            for id in ids {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
                p.arguments = ["simctl", "runtime", "delete", id]
                p.standardOutput = Pipe()
                let err = Pipe()
                p.standardError = err
                try? p.run()
                let errData = err.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                let after = self?.simctlJSON(["runtime", "list", "-j"]) as? [String: [String: Any]] ?? [:]
                let still = after.values.first { ($0["identifier"] as? String) == id }
                let state = still?["state"] as? String ?? ""
                if still == nil || state.localizedCaseInsensitiveContains("delet") {
                    ok += 1
                    freed += before[id]?.bytes ?? 0
                    if before[id]?.lastUsed == nil { neverUsed += 1 }
                } else {
                    failed += 1
                    if reason == nil {
                        let msg = (String(data: errData, encoding: .utf8) ?? "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        reason = msg.split(whereSeparator: \.isNewline).first.map(String.init)
                    }
                }
            }
            let sims = self?.collectSimulators() ?? []
            let runtimes = self?.collectRuntimes() ?? []
            let result = (ok: ok, failed: failed, freed: freed, neverUsed: neverUsed)
            DispatchQueue.main.async {
                CleanLog.record(bytes: result.freed, count: result.ok, byCategory: ["simRuntimes": result.freed], source: .runtimes)
                Analytics.runtimesDeleted(ok: result.ok, failed: result.failed,
                                          neverUsed: result.neverUsed, freedBytes: result.freed)
                self?.runtimeSpecificDeleteDone = (ok, failed, reason)
                self?.simulators = sims
                self?.simRuntimes = runtimes
                if ok > 0 { self?.scan() }
            }
        }
    }

    private func collectSimulators() -> [SimDevice] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        p.arguments = ["simctl", "list", "devices", "-j"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let devices = json["devices"] as? [String: [[String: Any]]] else { return [] }
        let root = home.appendingPathComponent("Library/Developer/CoreSimulator/Devices")
        let names = runtimeDisplayNames()
        var sims: [SimDevice] = []
        for (runtimeID, list) in devices {
            for dev in list {
                guard let udid = dev["udid"] as? String,
                      let name = dev["name"] as? String else { continue }
                // Só os disponíveis: os indisponíveis já têm o botão "apagar antigos".
                if let avail = dev["isAvailable"] as? Bool, !avail { continue }
                let b = size(of: root.appendingPathComponent(udid))
                guard b > minBytes else { continue }
                sims.append(SimDevice(id: udid, name: name, runtime: names[runtimeID] ?? prettyRuntime(runtimeID),
                                      bytes: b, booted: (dev["state"] as? String) == "Booted"))
            }
        }
        return sims.sorted { $0.bytes > $1.bytes }
    }

    /// "com.apple.CoreSimulator.SimRuntime.iOS-17-2" -> "iOS 17.2".
    private func prettyRuntime(_ id: String) -> String {
        guard let comp = id.split(separator: ".").last else { return id }
        let parts = comp.split(separator: "-", maxSplits: 1)
        guard parts.count == 2 else { return String(comp) }
        return "\(parts[0]) \(parts[1].replacingOccurrences(of: "-", with: "."))"
    }

    /// Apaga simuladores específicos por UDID via `simctl delete` (aceita vários).
    /// Irreversível (não passa pela Lixeira) — a UI confirma em dois cliques.
    /// Atualiza a lista e re-escaneia ao fim.
    func deleteSimulators(_ udids: [String]) {
        guard !udids.isEmpty else { return }
        Analytics.confirm("sims", "accepted")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let before = self?.simulatorDevicesBytes() ?? 0
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            p.arguments = ["simctl", "delete"] + udids
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            try? p.run()
            p.waitUntilExit()
            let ok = p.terminationStatus == 0
            if !ok { Analytics.failure("simulators", reason: "simctl_exit_\(p.terminationStatus)", count: udids.count) }
            let freed = max(0, before - (self?.simulatorDevicesBytes() ?? before))
            let refreshed = self?.collectSimulators() ?? []
            DispatchQueue.main.async {
                CleanLog.record(bytes: freed, count: ok ? udids.count : 0, byCategory: ["simulators": freed], source: .simulators)
                self?.simSpecificDeleteDone = ok ? udids.count : 0
                self?.simulators = refreshed
                if ok { self?.scan() }
            }
        }
    }

    /// Tamanho da pasta dos simuladores, pra medir o liberado de verdade ao
    /// apagar via simctl (que não diz quanto liberou).
    private func simulatorDevicesBytes() -> Int64 {
        size(of: home.appendingPathComponent("Library/Developer/CoreSimulator/Devices"))
    }

    /// Esvazia a Lixeira de verdade — mover pra Lixeira só libera espaço aqui.
    /// Best-effort: mede antes e remove o conteúdo (ignora itens travados/em uso).
    func emptyTrash() {
        Analytics.confirm("trash", "accepted")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let trash = self.home.appendingPathComponent(".Trash")
            let freed = self.size(of: trash)
            let fm = FileManager.default
            var removed = 0, failed = 0
            if let items = try? fm.contentsOfDirectory(at: trash, includingPropertiesForKeys: nil, options: []) {
                for item in items {
                    if (try? fm.removeItem(at: item)) != nil { removed += 1 } else { failed += 1 }
                }
            }
            DispatchQueue.main.async {
                Analytics.actionResult("empty_trash", ok: failed == 0, count: removed, bytes: freed)
                self.trashEmptiedBytes = freed
                self.scan()
            }
        }
    }

    /// Datas dos snapshots locais do Time Machine (o grosso do purgeable). Sem admin.
    /// Nome: com.apple.TimeMachine.2026-12-09-001122.local
    private func localSnapshotDates() -> [Date] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        p.arguments = ["listlocalsnapshots", "/"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        guard (try? p.run()) != nil else { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return (String(data: data, encoding: .utf8) ?? "")
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> Date? in
                guard let r = line.range(of: "com.apple.TimeMachine.") else { return nil }
                let stamp = line[r.upperBound...].prefix(17)
                return f.date(from: String(stamp))
            }
    }

    /// Espaço purgeável agora (capacidade "importante" − livre real).
    private func purgeableBytes() -> Int64 {
        let volume = URL(fileURLWithPath: NSHomeDirectory())
        guard let important = (try? volume.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
        else { return 0 }
        let (free, _) = diskSpace()
        return max(0, Int64(important) - free)
    }

    /// Recupera o espaço preso pelos snapshots locais do TM, do mais antigo pro
    /// mais novo (`tmutil thinlocalsnapshots`, urgência 4). Precisa de admin — o
    /// osascript mostra o prompt nativo do macOS (o app não é sandboxed). O
    /// backup no HD externo do TM NÃO é tocado; só some o histórico local.
    func thinLocalSnapshots() {
        Analytics.confirm("snapshots", "accepted")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let bytes = max(self?.purgeableBytes() ?? 0, 1_000_000_000)
            let script = "do shell script \"/usr/bin/tmutil thinlocalsnapshots / \(bytes) 4\" with administrator privileges"
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            try? p.run()
            p.waitUntilExit()
            // Status 1 do osascript costuma ser "usuário cancelou o pedido de senha".
            let ok = p.terminationStatus == 0
            let after = self?.localSnapshotDates().count ?? 0
            DispatchQueue.main.async {
                Analytics.actionResult("thin_snapshots", ok: ok, count: after)
                self?.scan()
            }
        }
    }

    // MARK: notificação de disco baixo

    private var notifyEnabled: Bool {
        (UserDefaults.standard.object(forKey: Prefs.notifyEnabled) as? Bool) ?? true
    }
    private var notifyThreshold: Double {
        (UserDefaults.standard.object(forKey: Prefs.notifyThreshold) as? Double) ?? Prefs.defaultThreshold
    }

    private var worktreeIdleDays: Int {
        (UserDefaults.standard.object(forKey: Prefs.worktreeIdleDays) as? Int) ?? Prefs.worktreeIdleDaysDefault
    }

    private var worktreeReminderEnabled: Bool {
        (UserDefaults.standard.object(forKey: Prefs.worktreeReminderEnabled) as? Bool) ?? true
    }

    /// Lembrete vencido mas sem scan recente (app fechado na barra de menu):
    /// pede UM scan por dia no máximo — o lembrete é avaliado no fim dele.
    func worktreeReminderIfDue() {
        let d = UserDefaults.standard
        guard worktreeReminderEnabled, !scanning else { return }
        let now = Date()
        guard now.timeIntervalSince1970 - d.double(forKey: Prefs.worktreeReminderLastTs)
                >= Prefs.worktreeReminderInterval else { return }
        guard lastScan.map({ now.timeIntervalSince($0) >= 86_400 }) ?? true else { return }
        scan(trigger: "reminder")
    }

    /// Avisa (no máx 1x por semana) quando há worktrees paradas somando ≥ 1 GB.
    /// Clicar na notificação abre a janela (ver AppDelegate).
    private func checkWorktreeReminder() {
        guard worktreeReminderEnabled else { return }
        let d = UserDefaults.standard
        let now = Date()
        guard now.timeIntervalSince1970 - d.double(forKey: Prefs.worktreeReminderLastTs)
                >= Prefs.worktreeReminderInterval else { return }
        let days = worktreeIdleDays
        let idle = targets.filter { $0.isIdleWorktree(days: days, now: now) }
        let total = idle.reduce(Int64(0)) { $0 + $1.bytes }
        guard !idle.isEmpty, total >= Prefs.worktreeReminderMinBytes else { return }
        d.set(now.timeIntervalSince1970, forKey: Prefs.worktreeReminderLastTs)
        let content = UNMutableNotificationContent()
        content.title = L10n.worktreeReminderTitle(count: idle.count, size: fmt(total))
        content.body = L10n.worktreeReminderBody(days: days)
        let req = UNNotificationRequest(identifier: Self.worktreeReminderID, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
        Analytics.worktreeReminder("sent", count: idle.count, idleDays: days, bytes: total)
    }

    static let worktreeReminderID = "harbofly.worktrees"

    /// Paisagem de worktrees pro analytics (1x por sessão; só contagens/GB).
    private func reportWorktreeLandscape() {
        let wts = targets.filter { $0.isWorktree && !$0.worktreePrune }
        let removable = wts.filter(\.isRemovableWorktree)
        let days = worktreeIdleDays
        Analytics.worktreesSeen(
            total: wts.count,
            removable: removable.count,
            locked: wts.filter { $0.detailKey == \L.worktreeLocked }.count,
            dirty: wts.filter { $0.detailKey == \L.worktreeDirty }.count,
            detached: wts.filter { $0.detailKey == \L.worktreeDetached }.count,
            orphanRepos: targets.filter(\.worktreePrune).count,
            idle: removable.filter { $0.isIdleWorktree(days: days) }.count,
            agent: wts.filter { $0.url.path.contains("/.claude/worktrees/") }.count,
            bytes: wts.reduce(0) { $0 + $1.bytes },
            removableBytes: removable.reduce(0) { $0 + $1.bytes })
    }

    /// Estado das preferências da lista (1x por sessão).
    private func reportUIPrefs() {
        let d = UserDefaults.standard
        Analytics.uiPrefs(tierOrder: d.string(forKey: Prefs.tierOrder).flatMap { $0.isEmpty ? nil : $0 }
                            ?? "safe,caution,info",
                          collapsed: d.string(forKey: Prefs.collapsedTiers) ?? "",
                          reminder: worktreeReminderEnabled,
                          idleDays: worktreeIdleDays,
                          autoWorktrees: d.bool(forKey: Prefs.autoCleanWorktrees))
    }

    private func checkLowSpaceNotification() {
        guard totalBytes > 0 else { return }
        let ratio = Double(freeBytes) / Double(totalBytes)
        let below = ratio < notifyThreshold
        defer { wasBelowThreshold = below }
        guard notifyEnabled, below, !wasBelowThreshold else { return }

        let content = UNMutableNotificationContent()
        content.title = L10n.lowSpaceTitle
        content.body = L10n.lowSpaceBody(pct: Int(ratio * 100), free: fmt(freeBytes))
        content.sound = .default
        let req = UNNotificationRequest(identifier: "harbofly.lowspace", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
        Analytics.notification("disk_low", "sent")
    }
}

// MARK: - UI

/// Aba ativa da janela.
enum Pane { case cleaner, map, duplicates, uninstall, startup, processes, stats, settings }

/// Onde o `ContentView` está: a janela (barra lateral e abas) ou o painel rápido
/// da barra de menu. A lógica de limpeza e as confirmações são as mesmas.
enum ContentLayout { case window, menuBar }

/// Estado que a barra de menu e a janela dividem: a aba aberta e pedidos que o
/// painel rápido faz para a janela (abrir em Ajustes, abrir a mensagem).
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    @Published var pane: Pane = .cleaner
    /// Seção para onde os Ajustes abrem rolados ("pastas", "auto").
    @Published var settingsAnchor: String?
    @Published var openFeedback = false
}

struct ContentView: View {
    @ObservedObject var scanner: DiskScanner
    @ObservedObject var updater: Updater
    @ObservedObject var duplicates: DuplicateScanner
    @ObservedObject var uninstaller: AppUninstaller
    @ObservedObject var startup: StartupManager
    @ObservedObject var processes: DevProcessesManager
    @ObservedObject var account: AccountManager
    @ObservedObject private var hibernation = HibernationManager.shared
    @ObservedObject private var mapper = DiskMapper.shared
    @ObservedObject private var router = AppRouter.shared
    @Environment(\.openWindow) private var openWindow
    var layout: ContentLayout = .window
    private var pane: Pane {
        get { router.pane }
        nonmutating set { router.pane = newValue }
    }
    @State private var selection = Set<UUID>()
    @State private var cleanerQuery = ""
    @State private var cleanerSort: CleanerSort = .size
    @AppStorage(Prefs.collapsedTiers) private var collapsedTiers = ""
    @AppStorage(Prefs.tierOrder) private var tierOrder = ""
    @State private var tierDropTarget: Tier? = nil
    @State private var confirming = false
    /// Origem da exclusão em confirmação: a faixa de limpeza rápida ou a seleção manual.
    @State private var confirmingSource: CleanSource = .manual
    /// Lista "o que sai" aberta na faixa de limpeza rápida.
    @State private var quickCleanListOpen = false
    @State private var confirmingSimDelete = false
    @State private var confirmingRuntimeDelete = false
    @State private var confirmingEmptyTrash = false
    @State private var confirmingThinSnapshots = false
    @State private var showSimList = false
    @State private var simSelection = Set<String>()
    @State private var confirmingSimSpecificDelete = false
    @State private var runtimeSelection = Set<String>()
    @State private var confirmingRuntimeSpecificDelete = false
    @State private var launchAtLogin = false
    @State private var showSupport = false
    /// Resumo do ano aberto por cima da janela (nil = fechado).
    @State private var yearRecap: YearRecap?
    /// Ano cujo convite do resumo o usuário já viu/dispensou.
    @AppStorage(Prefs.recapPromptYear) private var recapPromptYear = 0
    @State private var pixCopied = false
    @State private var showFeedback = false
    /// Pastas de projeto: lidas ao abrir a janela e os Ajustes.
    @State private var projectFolders: [DevRoots.Folder] = []
    @State private var projectFoldersChanged = false
    /// Pastas observadas (espelho de WatchedFolders, pra a tela reagir).
    @State private var watchedPaths: [String] = WatchedFolders.paths()
    @State private var watchedNotice: String? = nil
    @State private var projectFolderRefused = false
    @State private var feedbackText = ""
    @State private var feedbackContact = ""
    /// Categoria do feedback: "bug" | "idea" | "other" (segmenta os insights).
    @State private var feedbackType = "idea"
    @State private var feedbackSending = false
    @State private var feedbackSent = false
    @State private var feedbackFailed = false
    /// Força a seção de doação mesmo pra quem já apoiou (quando o próprio usuário
    /// clica em "Apoiar" no rodapé).
    @State private var manualSupport = false
    /// Oferta proativa de auto-clean após algumas limpezas manuais.
    @State private var showAutoOffer = false

    @AppStorage(Prefs.deletePermanently) private var deletePermanently = false
    @AppStorage(Prefs.notifyEnabled) private var notifyEnabled = true
    @AppStorage(Prefs.notifyThreshold) private var notifyThreshold = Prefs.defaultThreshold
    @AppStorage(Prefs.hasSupported) private var hasSupported = false
    @AppStorage(Prefs.donateSnoozeUntil) private var donateSnoozeUntil = 0.0
    @AppStorage(Prefs.donateSnoozeCount) private var donateSnoozeCount = 0
    @AppStorage(Prefs.totalFreedBytes) private var totalFreedBytes = 0
    @AppStorage(Prefs.autoCleanEnabled) private var autoCleanEnabled = false
    @AppStorage(Prefs.autoCleanTrigger) private var autoCleanTrigger = "daily"
    @AppStorage(Prefs.autoCleanScope) private var autoCleanScope = "all"
    @AppStorage(Prefs.autoCleanMinBytes) private var autoCleanMinBytes = Prefs.autoCleanMinBytesDefault
    @AppStorage(Prefs.autoCleanWorktrees) private var autoCleanWorktrees = false
    @AppStorage(Prefs.worktreeReminderEnabled) private var worktreeReminderEnabled = true
    @AppStorage(Prefs.worktreeIdleDays) private var worktreeIdleDays = Prefs.worktreeIdleDaysDefault
    @AppStorage(Prefs.autoCleanLastCleanTs) private var autoCleanLastCleanTs = 0.0
    @AppStorage(Prefs.autoCleanLastBytes) private var autoCleanLastBytes = 0.0
    @AppStorage(Prefs.autoCleanLastCount) private var autoCleanLastCount = 0
    @AppStorage(Prefs.manualCleanCount) private var manualCleanCount = 0
    @AppStorage(Prefs.autoOfferSnoozeUntil) private var autoOfferSnoozeUntil = 0.0
    @AppStorage(Prefs.autoOfferSnoozeCount) private var autoOfferSnoozeCount = 0
    // Observa a troca manual de idioma: ao mudar, a View re-renderiza e o L10n
    // (computado) já devolve as strings no idioma novo.
    @AppStorage(Prefs.language) private var language = "system"

    /// Só pede doação se a pessoa nunca apoiou e o snooze já venceu.
    private var shouldAskDonate: Bool {
        !hasSupported && Date().timeIntervalSince1970 > donateSnoozeUntil
    }

    /// Oferece automatizar quando a pessoa já limpou manualmente algumas vezes,
    /// ainda não ligou o auto-clean e o snooze da oferta já venceu.
    private var shouldOfferAutoClean: Bool {
        !autoCleanEnabled
            && manualCleanCount >= Prefs.autoOfferThreshold
            && Date().timeIntervalSince1970 > autoOfferSnoozeUntil
    }

    private let timer = Timer.publish(every: 1800, on: .main, in: .common).autoconnect()

    // Recuperável = só o que o app realmente apaga (exclui o tier informativo).
    private var reclaimable: Int64 { scanner.targets.filter { !$0.tier.isReadOnly }.reduce(0) { $0 + $1.bytes } }
    private var selectedTargets: [CleanTarget] { scanner.targets.filter { selection.contains($0.id) } }
    private var selectedBytes: Int64 { selectedTargets.reduce(0) { $0 + $1.bytes } }
    private var safeTargets: [CleanTarget] { scanner.targets.filter { $0.tier == .safe } }
    private var staleTargets: [CleanTarget] {
        scanner.targets.filter { !$0.tier.isReadOnly && ($0.staleDays ?? 0) >= Prefs.staleThresholdDays }
    }
    private var cautionTargets: [CleanTarget] { scanner.targets.filter { $0.tier == .caution } }
    private var infoTargets: [CleanTarget] { scanner.targets.filter { $0.tier == .info } }
    private var watchedTargets: [CleanTarget] { scanner.targets.filter { $0.tier == .watched } }
    private var freeRatio: Double {
        scanner.totalBytes > 0 ? Double(scanner.freeBytes) / Double(scanner.totalBytes) : 1
    }

    private func relPath(_ url: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return url.path.replacingOccurrences(of: home, with: "~")
    }

    // Guard de segurança: limpar caches do Xcode com ele aberto pode
    // atrapalhar um build em andamento — avisa antes de confirmar.
    private var xcodeIsRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.apple.dt.Xcode" }
    }
    private var selectionTouchesXcode: Bool {
        selectedTargets.contains { $0.url.path.contains("/Library/Developer/Xcode/") }
    }

    /// Observadores só de analytics (ajustes e confirmações). Separados do
    /// `body` porque a cadeia inteira de modificadores estourava o tempo de
    /// checagem de tipos do compilador no CI (SDK do macOS 15).
    private var analyticsObservers: some View {
        Color.clear.frame(width: 0, height: 0)
            .onChange(of: notifyEnabled) { _, on in Analytics.settingChanged("disk_alert", on ? "on" : "off") }
            .onChange(of: notifyThreshold) { _, t in Analytics.settingChanged("disk_alert_pct", Analytics.percentBucket(t)) }
            .onChange(of: language) { _, l in Analytics.settingChanged("language", l) }
            .onChange(of: autoCleanMinBytes) { _, b in
                Analytics.settingChanged("autoclean_min_gb", "\(b / 1_000_000_000)")
            }
            .onChange(of: confirming) { _, on in
                if on { Analytics.confirm(confirmingSource == .quick ? "quick" : "cleaner", "shown") }
            }
            .onChange(of: confirmingSimDelete) { _, on in if on { Analytics.confirm("sims_unavailable", "shown") } }
            .onChange(of: confirmingRuntimeDelete) { _, on in if on { Analytics.confirm("runtimes_unused", "shown") } }
            .onChange(of: confirmingEmptyTrash) { _, on in if on { Analytics.confirm("trash", "shown") } }
            .onChange(of: confirmingThinSnapshots) { _, on in if on { Analytics.confirm("snapshots", "shown") } }
            .onChange(of: confirmingSimSpecificDelete) { _, on in if on { Analytics.confirm("sims", "shown") } }
            .onChange(of: confirmingRuntimeSpecificDelete) { _, on in if on { Analytics.confirm("runtimes", "shown") } }
    }

    var body: some View {
        ZStack {
            Group {
                if layout == .menuBar { menuPanel } else { windowLayout }
            }
            .disabled(confirming || showSupport || showFeedback || showAutoOffer || yearRecap != nil)

            if confirming { confirmOverlay }
            if showAutoOffer { autoCleanOfferOverlay }
            if showSupport { supportOverlay }
            if showFeedback { feedbackOverlay }
            if let recap = yearRecap {
                ZStack {
                    Color.black.opacity(0.4).ignoresSafeArea()
                    YearRecapView(recap: recap) { yearRecap = nil }
                }
            }
        }
        .frame(width: layout == .menuBar ? Self.menuWidth : nil)
        .frame(minWidth: layout == .window ? Self.windowMinWidth : nil,
               minHeight: layout == .window ? Self.windowMinHeight : nil)
        .onAppear {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            UserDefaults.standard.set(launchAtLogin, forKey: Prefs.loginItemOn)
            Analytics.paneSwitched(to: layout == .menuBar ? "menu" : "cleaner")
            ScanLog.record()   // o usuário abriu a janela: conta como uso (máx 1/h)
            PriceFeed.refreshIfDue()   // o app fica aberto por semanas: checa ao abrir também
            if scanner.targets.isEmpty { scanner.scan(trigger: "open") }
            projectFolders = DevRoots.folders(home: FileManager.default.homeDirectoryForCurrentUser)
            if layout == .window {
                scanner.cleanerVisible = (pane == .cleaner)
                if router.openFeedback { router.openFeedback = false; showFeedback = true }
            } else if !processes.scannedOnce {
                processes.scan()
            }
        }
        .onDisappear {
            if layout == .window { scanner.cleanerVisible = false }
        }
        .onChange(of: router.openFeedback) { _, open in
            guard open, layout == .window else { return }
            router.openFeedback = false
            showFeedback = true
        }
        .onReceive(timer) { _ in scanner.scan(trigger: "timer") }
        .onChange(of: pane) { old, p in
            // A barra de menu não mostra abas: só a janela reage.
            guard layout == .window else { return }
            if old == .settings { rescanIfFoldersChanged() }
            if p == .settings {
                projectFolders = DevRoots.folders(home: FileManager.default.homeDirectoryForCurrentUser)
                projectFolderRefused = false
            }
            scanner.cleanerVisible = (p == .cleaner)
            let name: String
            switch p {
            case .cleaner: name = "cleaner"
            case .map: name = "map"
            case .duplicates: name = "duplicates"
            case .uninstall: name = "uninstall"
            case .startup: name = "startup"
            case .processes: name = "processes"
            case .stats: name = "history"
            case .settings: name = "settings"
            }
            Analytics.paneSwitched(to: name)     // tempo em cada aba
            if p == .duplicates { Analytics.featureUsed("duplicates") }
            else if p == .map { Analytics.featureUsed("map") }
            else if p == .stats { Analytics.featureUsed("history") }
            else if p == .startup { Analytics.featureUsed("startup") }
        }
        .onChange(of: autoCleanEnabled) { _, _ in reportAutoCleanConfig() }
        .onChange(of: autoCleanTrigger) { _, _ in reportAutoCleanConfig() }
        .onChange(of: autoCleanScope) { _, _ in reportAutoCleanConfig() }
        .onChange(of: autoCleanWorktrees) { _, _ in reportAutoCleanConfig() }
        .onChange(of: worktreeReminderEnabled) { _, on in
            Analytics.uiChanged(kind: "wt_reminder", value: on ? "on" : "off")
        }
        .onChange(of: worktreeIdleDays) { _, d in Analytics.uiChanged(kind: "idle_days", value: "\(d)") }
        .background(analyticsObservers)
        .onChange(of: cleanerSort) { _, s in Analytics.uiChanged(kind: "sort", value: "\(s)") }
        .onChange(of: scanner.justCleaned) { _, cleaned in
            guard cleaned else { return }
            scanner.justCleaned = false
            guard scanner.lastFreedBytes > 0 else { return }
            // No pico de valor (acabou de limpar), ou oferece automatizar (se
            // ainda faz na mão), ou cai no card de conquista/apoio de sempre.
            if shouldOfferAutoClean {
                Analytics.offer("shown")
                showAutoOffer = true
            } else {
                pixCopied = false
                showSupport = true
            }
        }
    }

    // Abre a janela de app (dock + foco), fora da barra de menu.
    func openMainWindow() {
        presentMainWindow(using: openWindow)
    }

    private func reportAutoCleanConfig() {
        Analytics.userProps = Analytics.collectUserProperties()
        Analytics.autoCleanConfigured(enabled: autoCleanEnabled, trigger: autoCleanTrigger,
                                      scope: autoCleanScope, worktrees: autoCleanWorktrees)
    }

    private func setLoginItem(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            UserDefaults.standard.set(enabled, forKey: Prefs.loginItemOn)
            Analytics.settingChanged("login_item", enabled ? "on" : "off")
        } catch {
            // reverte o toggle pro estado real se falhar
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            Analytics.failure("login_item", reason: enabled ? "register" : "unregister")
        }
    }

    private func copyPix() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(Support.pixKey, forType: .string)
        Analytics.support("pix_copied", manual: manualSupport)
        pixCopied = true
        hasSupported = true // quem copiou o PIX não é mais incomodado
    }

    /// "Agora não": adia a próxima pergunta por um intervalo crescente.
    private func snoozeDonate() {
        Analytics.support("snoozed", manual: manualSupport)
        let days = Prefs.snoozeDays[min(donateSnoozeCount, Prefs.snoozeDays.count - 1)]
        donateSnoozeUntil = Date().timeIntervalSince1970 + days * 86_400
        donateSnoozeCount += 1
        showSupport = false
        manualSupport = false
    }

    /// Liga o auto-clean no preset mais seguro (fim do dia, só caches),
    /// direto da oferta proativa. A UI de config no rodapé fica disponível
    /// pra ajustar depois.
    private func acceptAutoOffer() {
        Analytics.offer("accepted")
        autoCleanEnabled = true
        autoCleanTrigger = "daily"   // = "No fim do dia"
        autoCleanScope = "caches"
        showAutoOffer = false
    }

    /// "Agora não" na oferta: adia por intervalo crescente (mesma escada da doação).
    private func snoozeAutoOffer() {
        Analytics.offer("snoozed")
        let days = Prefs.snoozeDays[min(autoOfferSnoozeCount, Prefs.snoozeDays.count - 1)]
        autoOfferSnoozeUntil = Date().timeIntervalSince1970 + days * 86_400
        autoOfferSnoozeCount += 1
        showAutoOffer = false
        // Não perde o card de conquista/apoio dessa limpeza.
        pixCopied = false
        showSupport = true
    }

    /// Oferta proativa: "você já limpou N vezes, quer automatizar?".
    private var autoCleanOfferOverlay: some View {
        overlayCard {
            VStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.system(size: 40)).foregroundStyle(.tint)
                Text(L10n.autoOfferTitle(count: manualCleanCount))
                    .font(.headline).multilineTextAlignment(.center)
                Text(L10n.autoOfferBody)
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    acceptAutoOffer()
                } label: {
                    Text(L10n.autoOfferYes).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    snoozeAutoOffer()
                } label: {
                    Text(L10n.notNow).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: Compartilhar conquista

    /// Card 1200x675 (proporção OG/Twitter) com o quanto foi recuperado.
    private func makeShareImage(freed: Int64) -> NSImage {
        ShareCard.render { draw in
            draw(L10n.shareCardVerb, .systemFont(ofSize: 60, weight: .semibold), ShareCard.muted, 470)
            draw(fmt(freed), .systemFont(ofSize: 150, weight: .heavy), ShareCard.teal, 350)
            draw(L10n.shareCardTail, .systemFont(ofSize: 44, weight: .medium), ShareCard.ink, 190)
            draw("harbofly.app", .monospacedSystemFont(ofSize: 34, weight: .regular), ShareCard.muted, 95)
        }
    }

    private func shareAchievement() {
        Analytics.shared("achievement")
        let image = makeShareImage(freed: scanner.lastFreedBytes)
        let text = L10n.shareText(fmt(scanner.lastFreedBytes))
        showSharePicker([image, text])
    }

    // MARK: Overlays (inline — não fecham o popover da barra de menu)

    private func overlayCard<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            content()
                .padding(22)
                .frame(width: 320)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .shadow(radius: 24)
        }
    }

    private var confirmOverlay: some View {
        overlayCard {
            VStack(spacing: 14) {
                Text(L10n.confirmTitle(count: selectedTargets.count, size: fmt(selectedBytes)))
                    .font(.headline).multilineTextAlignment(.center)

                // O que exatamente sai, antes do botão final.
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(selectedTargets.sorted { $0.bytes > $1.bytes }) { targetSummaryRow($0) }
                    }
                }
                .frame(maxHeight: 150)
                .fixedSize(horizontal: false, vertical: true)

                Picker("", selection: $deletePermanently) {
                    Text(L10n.moveToTrash).tag(false)
                    Text(L10n.deleteForever).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(deletePermanently ? L10n.permanentExplainer : L10n.trashExplainer)
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if selectedTargets.contains(where: { $0.isDocker }) {
                    Text(L10n.dockerPruneNote)
                        .font(.callout).foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if selectedTargets.contains(where: { $0.isGitGC }) {
                    Text(L10n.gitGCNote)
                        .font(.callout).foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if selectedTargets.contains(where: { $0.isWorktree }) {
                    Text(L10n.worktreeRemoveNote)
                        .font(.callout).foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if selectionTouchesXcode && xcodeIsRunning {
                    Text(L10n.xcodeRunningNote)
                        .font(.callout).foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(role: .destructive) {
                    let items = selectedTargets
                    let perm = deletePermanently
                    selection.removeAll()
                    confirming = false
                    manualCleanCount += 1 // alimenta a oferta proativa de auto-clean
                    Analytics.confirm(confirmingSource == .quick ? "quick" : "cleaner", "accepted")
                    scanner.delete(items, permanently: perm, source: confirmingSource)
                } label: {
                    Text(deletePermanently ? L10n.deletePermanentlyBtn : L10n.moveToTrash)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(deletePermanently ? .red : .accentColor)
                Button(L10n.cancel) { confirming = false }
                    .buttonStyle(.bordered)
            }
        }
    }

    private var supportOverlay: some View {
        let freed = scanner.lastFreedBytes
        let askDonate = manualSupport || shouldAskDonate
        return overlayCard {
            VStack(spacing: 14) {
                Text(freed > 0 ? "🎉" : "☕").font(.system(size: 44))
                Text(freed > 0
                     ? (scanner.lastDeletePermanent
                        ? L10n.recovered(fmt(freed - scanner.lastTempTrashedBytes))
                        : L10n.trashed(fmt(freed)))
                     : L10n.thanks)
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                if freed > 0 && scanner.lastDeletePermanent && scanner.lastTempTrashedBytes > 0 {
                    Text(L10n.tempTrashedNote(fmt(scanner.lastTempTrashedBytes)))
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                // Histórico: quanto o app já liberou na vida toda.
                if totalFreedBytes > 0 && Int64(totalFreedBytes) != freed {
                    Text(L10n.totalFreed(fmt(Int64(totalFreedBytes))))
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                // O total em dinheiro (preço de SSD da Apple): pico de
                // gratidão é o melhor momento pro pedido de café logo abaixo.
                if Double(totalFreedBytes) * SSDPricing.perByte >= 1 {
                    Text(L10n.recapMoneyShort(fmtMoney(Double(totalFreedBytes) * SSDPricing.perByte)))
                        .font(.caption.bold()).foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }

                // Momento de valor: compartilhar a conquista (só após uma limpeza real).
                if freed > 0 {
                    Button {
                        shareAchievement()
                    } label: {
                        Label(L10n.share, systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    // A pergunta na hora em que a pessoa acabou de ver o resultado:
                    // escondida no rodapé, a tela de mensagem quase não era aberta.
                    Button {
                        showSupport = false
                        manualSupport = false
                        Analytics.feedbackOpened(from: "after_clean")
                        showFeedback = true
                    } label: {
                        Label(L10n.feedbackCta, systemImage: "bubble.left")
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                }

                if askDonate {
                    Text(L10n.donateAsk)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .onAppear { Analytics.support("shown", manual: manualSupport) }

                    Button {
                        copyPix()
                    } label: {
                        Label(pixCopied ? L10n.pixCopied : L10n.copyPix,
                              systemImage: pixCopied ? "checkmark.circle.fill" : "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    if let url = URL(string: Support.webURL) {
                        Button {
                            Analytics.support("link_opened", manual: manualSupport)
                            NSWorkspace.shared.open(url)
                            hasSupported = true
                        } label: {
                            Label("Buy Me a Coffee", systemImage: "safari").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    HStack {
                        Button(L10n.alreadySupported) {
                            Analytics.support("already", manual: manualSupport)
                            hasSupported = true; showSupport = false; manualSupport = false
                        }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.notNow) { snoozeDonate() }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                } else {
                    Button(L10n.close) { showSupport = false }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var feedbackOverlay: some View {
        overlayCard {
            VStack(spacing: 14) {
                if feedbackSent {
                    Text("💙").font(.system(size: 44))
                    Text(L10n.feedbackThanks)
                        .font(.title3.bold()).multilineTextAlignment(.center)
                    Button {
                        closeFeedback()
                    } label: {
                        Text(L10n.close).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Image(systemName: "bubble.left.and.text.bubble.right")
                        .font(.system(size: 40)).foregroundStyle(.tint)
                    Text(L10n.feedbackTitle).font(.headline)
                    Text(L10n.feedbackSubtitle)
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    Picker("", selection: $feedbackType) {
                        Text(L10n.feedbackTypeBug).tag("bug")
                        Text(L10n.feedbackTypeIdea).tag("idea")
                        Text(L10n.feedbackTypeOther).tag("other")
                    }
                    .pickerStyle(.segmented).labelsHidden()

                    TextEditor(text: $feedbackText)
                        .font(.body)
                        .frame(height: 90)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

                    TextField(L10n.feedbackContactPlaceholder, text: $feedbackContact)
                        .textFieldStyle(.roundedBorder)

                    Text(L10n.feedbackPrivacyNote)
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if feedbackFailed {
                        Text(L10n.feedbackError)
                            .font(.caption).foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                    }

                    Button {
                        sendFeedback()
                    } label: {
                        Text(feedbackSending ? L10n.feedbackSending : L10n.feedbackSend)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(feedbackSending
                              || feedbackText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button(L10n.cancel) { closeFeedback() }
                        .buttonStyle(.bordered)
                        .disabled(feedbackSending)
                }
            }
        }
    }

    private func sendFeedback() {
        feedbackFailed = false
        feedbackSending = true
        let message = feedbackText, contact = feedbackContact, type = feedbackType
        Task { @MainActor in
            let ok = await Feedback.send(message: message, contact: contact, type: type)
            feedbackSending = false
            if ok {
                Analytics.feedbackSent(type: type)
                feedbackSent = true
                feedbackText = ""
                feedbackContact = ""
                feedbackType = "idea"
            } else {
                Analytics.failure("feedback")
                feedbackFailed = true
            }
        }
    }

    private func closeFeedback() {
        showFeedback = false
        feedbackSent = false
        feedbackFailed = false
    }

    // MARK: pastas de projeto

    /// Abre os Ajustes, rolados até `anchor` ("pastas", "auto") se pedido. Da
    /// barra de menu, abre a janela já nos Ajustes.
    private func openSettings(_ anchor: String? = nil) {
        router.settingsAnchor = anchor
        Analytics.uiChanged(kind: "settings", value: anchor ?? "opened")
        open(.settings)
    }

    /// Leva a janela para `target`; da barra de menu, abre a janela antes.
    private func open(_ target: Pane) {
        pane = target
        if layout == .menuBar { openMainWindow() }
    }

    private func reloadProjectFolders() {
        projectFolders = DevRoots.folders(home: FileManager.default.homeDirectoryForCurrentUser)
        projectFoldersChanged = true
    }

    /// Se as pastas de projeto mudaram, varre de novo para os itens refletirem.
    /// Um scan em andamento é descartado (com o auto-clean que viria depois
    /// dele): começou com as pastas antigas.
    private func rescanIfFoldersChanged() {
        guard projectFoldersChanged, !scanner.deleting else { return }
        projectFoldersChanged = false
        _ = scanner.abandonInFlightScan()
        scanner.scan()
    }

    /// O botão do cartão na limpeza: acrescenta e já varre de novo.
    private func addProjectFolderFromCard() {
        projectFoldersChanged = false
        projectFolderRefused = false
        addProjectFolder()
        rescanIfFoldersChanged()
    }

    private func addProjectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.projectFoldersAdd
        guard panel.runModal() == .OK else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser
        var refused = false
        for u in panel.urls where !DevRoots.add(u, home: home) { refused = true }
        projectFolderRefused = refused
        Analytics.uiChanged(kind: "project_folders", value: refused ? "refused" : "added")
        reloadProjectFolders()
    }

    private func projectFolderRow(_ f: DevRoots.Folder) -> some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { !f.excluded },
                set: { on in
                    DevRoots.setExcluded(f, !on)
                    Analytics.uiChanged(kind: "project_folders", value: on ? "included" : "excluded")
                    reloadProjectFolders()
                }))
                .toggleStyle(.checkbox).labelsHidden()
            VStack(alignment: .leading, spacing: 1) {
                Text(f.url.lastPathComponent).font(.callout).lineLimit(1)
                Text(f.url.path.replacingOccurrences(
                        of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                    .font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Text(f.origin == .detected ? L10n.projectFolderDetected : L10n.projectFolderAdded)
                .font(.caption2).foregroundStyle(.secondary)
            if f.origin == .added {
                Button {
                    DevRoots.forget(f)
                    Analytics.uiChanged(kind: "project_folders", value: "forgotten")
                    reloadProjectFolders()
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.caption)
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help(L10n.projectFolderForget)
            }
        }
        .opacity(f.excluded ? 0.55 : 1)
    }

    /// Configuração do auto-clean (só aparece com o toggle ligado):
    /// quando, o quê, piso mínimo e a última limpeza (histórico no tooltip).
    private var autoCleanConfig: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(L10n.autoCleanWhenLabel).font(.caption).foregroundStyle(.secondary).fixedSize()
                Picker("", selection: $autoCleanTrigger) {
                    Text(L10n.autoCleanEndOfDay).tag("daily")
                    Text(L10n.autoCleanStartOfDay).tag("startofday")
                    Text(L10n.autoCleanXcode).tag("xcode")
                    Text(L10n.autoCleanWeekly).tag("weekly")
                    Text(L10n.autoCleanLowDisk).tag("lowdisk")
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()

                Text(L10n.autoCleanMinLabel).font(.caption).foregroundStyle(.secondary)
                    .fixedSize()
                    .padding(.leading, 6)
                Picker("", selection: $autoCleanMinBytes) {
                    Text("500 MB").tag(500_000_000)
                    Text("1 GB").tag(1_000_000_000)
                    Text("5 GB").tag(5_000_000_000)
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
                Spacer()
            }
            HStack(spacing: 6) {
                Text(L10n.autoCleanScopeLabel).font(.caption).foregroundStyle(.secondary)
                Picker("", selection: $autoCleanScope) {
                    Text(L10n.autoCleanScopeCaches).tag("caches")
                    Text(L10n.autoCleanScopeAll).tag("all")
                    Text(L10n.autoCleanScopeMax).tag("max")
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
                Spacer()
            }
            Toggle(L10n.autoCleanWorktreesToggle(days: worktreeIdleDays), isOn: $autoCleanWorktrees)
                .toggleStyle(.checkbox).font(.caption)
                .help(L10n.autoCleanWorktreesHelp)
            Text(L10n.autoCleanNote)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if autoCleanLastCleanTs > 0 {
                Text(L10n.autoCleanLast(
                    date: Date(timeIntervalSince1970: autoCleanLastCleanTs)
                        .formatted(date: .abbreviated, time: .shortened),
                    size: fmt(Int64(autoCleanLastBytes)),
                    count: autoCleanLastCount))
                    .font(.caption).foregroundStyle(.secondary)
                    .help(autoCleanHistoryHelp)
            } else {
                Text(L10n.autoCleanNever)
                    .font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.leading, 20)
    }

    /// Tooltip com as últimas limpezas automáticas.
    private var autoCleanHistoryHelp: String {
        let hist = UserDefaults.standard.array(forKey: Prefs.autoCleanHistory) as? [[String: Double]] ?? []
        return hist.map { e in
            let when = Date(timeIntervalSince1970: e["ts"] ?? 0)
                .formatted(date: .abbreviated, time: .shortened)
            return "\(when) — \(fmt(Int64(e["bytes"] ?? 0)))"
        }.joined(separator: "\n")
    }

    /// Espaço livre em destaque, a barra do disco e quanto dá para recuperar.
    /// Na barra lateral da janela e no painel da barra de menu.
    private func diskSummary(big: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(fmt(scanner.freeBytes)).font(.system(size: big, weight: .bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(L10n.freeOfShort(fmt(scanner.totalBytes))).font(.caption).foregroundStyle(.secondary)
            ProgressView(value: 1 - freeRatio)
                .tint(freeRatio < 0.1 ? .red : (freeRatio < 0.2 ? .orange : .accentColor))
            HStack(spacing: 4) {
                Text(fmt(reclaimable)).font(.caption.bold()).monospacedDigit()
                Text(L10n.canRecover).font(.caption)
            }
            .foregroundStyle(reclaimable > 0 ? .green : .secondary)
            if hibernation.busyPath != nil {
                Label(L10n.hibernating, systemImage: "archivebox")
                    .font(.caption2).foregroundStyle(.secondary)
            } else if let err = hibernation.lastError {
                Text(err).font(.caption2).foregroundStyle(.red)
            }
            if case .filling(let days, _) = scanner.forecast, days <= DiskForecast.headerDays {
                Text(L10n.forecastHeader(days: days))
                    .font(.caption2).foregroundStyle(days < DiskForecast.notifyDays ? .orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Casa a busca do cleaner por nome do item ou caminho.
    private func matchesQuery(_ t: CleanTarget) -> Bool {
        let q = cleanerQuery.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return true }
        return t.displayLabel.lowercased().contains(q) || t.url.path.lowercased().contains(q)
    }

    private var listSection: some View {
        Group {
            if scanner.targets.isEmpty {
                Text(scanner.scanning ? L10n.scanning : L10n.nothingFound)
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                let safe = sortedTargets(safeTargets.filter(matchesQuery))
                let caution = sortedTargets(cautionTargets.filter(matchesQuery))
                let info = sortedTargets(infoTargets.filter(matchesQuery))
                let watched = sortedTargets(watchedTargets.filter(matchesQuery))
                HStack(spacing: 6) {
                    Text(L10n.sortBy).font(.caption).foregroundStyle(.secondary)
                    Picker("", selection: $cleanerSort) {
                        ForEach(CleanerSort.allCases, id: \.self) { Text(cleanerSortLabel($0)).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass").font(.caption).foregroundStyle(.secondary)
                        TextField(L10n.searchApps, text: $cleanerQuery).textFieldStyle(.plain).frame(width: 150)
                        if !cleanerQuery.isEmpty {
                            Button { cleanerQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.gray.opacity(0.12)).clipShape(Capsule())
                    .fixedSize()
                }
                ScrollView {
                    // Cabeçalho do grupo fica preso no topo enquanto os itens dele rolam.
                    LazyVStack(alignment: .leading, spacing: 6, pinnedViews: [.sectionHeaders]) {
                        if safe.isEmpty && caution.isEmpty && info.isEmpty && watched.isEmpty {
                            Text(L10n.nothingFound).font(.callout).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 120)
                        }
                        let byTier: [Tier: [CleanTarget]] = [.safe: safe, .caution: caution, .info: info,
                                                             .watched: watched]
                        ForEach(orderedTiers, id: \.self) { tier in
                            let items = byTier[tier] ?? []
                            if !items.isEmpty {
                                // Só grupo aberto vira Section fixada: cabeçalho de grupo
                                // recolhido (sem itens) também ficava preso e encavalava.
                                if isExpanded(tier) {
                                    Section {
                                        ForEach(items) { tier.isReadOnly ? AnyView(infoRow($0)) : AnyView(row($0)) }
                                    } header: {
                                        tierHeader(tierTitle(tier), tier, items)
                                            .background(Color(nsColor: .windowBackgroundColor))   // opaco
                                    }
                                } else {
                                    tierHeader(tierTitle(tier), tier, items)
                                }
                            }
                        }
                    }
                    .padding(.trailing, 4)
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    /// Cabeçalho de tier: clicar recolhe/expande (o estado persiste; com busca
    /// ativa fica tudo expandido, senão o resultado some numa seção fechada).
    /// Arrastar pela alça e soltar em outro cabeçalho reordena as seções.
    private func tierHeader(_ title: String, _ tier: Tier, _ items: [CleanTarget]) -> some View {
        let total = items.reduce(Int64(0)) { $0 + $1.bytes }
        let expanded = isExpanded(tier)
        let selectedHere = items.filter { selection.contains($0.id) }.count
        let order = orderedTiers
        let idx = order.firstIndex(of: tier) ?? 0
        return HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal")
                .font(.caption).foregroundStyle(.tertiary)
                .help(L10n.dragToReorder)
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { toggleCollapsed(tier) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption.bold()).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                    Text(title).font(.subheadline.bold()).foregroundStyle(.secondary)
                    Text("\(items.count)").font(.caption.monospacedDigit()).foregroundStyle(.tertiary)
                    // Recolhida, a seção ainda pode ter itens marcados: mostra quantos.
                    if !expanded && selectedHere > 0 {
                        Label("\(selectedHere)", systemImage: "checkmark.circle.fill")
                            .font(.caption.monospacedDigit()).foregroundStyle(Color.accentColor)
                    }
                    Spacer()
                    Text(fmt(total)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4).padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.accentColor, lineWidth: tierDropTarget == tier ? 1.5 : 0)
        )
        .padding(.top, 2)
        .contentShape(Rectangle())
        .draggable(tier.key) {
            Text(title).font(.subheadline.bold()).padding(6)
        }
        .dropDestination(for: String.self) { keys, _ in
            guard let key = keys.first else { return false }
            withAnimation(.easeInOut(duration: 0.15)) { moveTier(key: key, onto: tier) }
            return true
        } isTargeted: { targeted in
            if targeted { tierDropTarget = tier } else if tierDropTarget == tier { tierDropTarget = nil }
        }
        .contextMenu {
            Button(L10n.moveUp) { withAnimation { moveTier(tier, by: -1) } }.disabled(idx == 0)
            Button(L10n.moveDown) { withAnimation { moveTier(tier, by: 1) } }.disabled(idx == order.count - 1)
        }
    }

    private func tierTitle(_ tier: Tier) -> String {
        switch tier {
        case .safe: return L10n.tierSafe
        case .caution: return L10n.tierCaution
        case .info: return L10n.tierInfo
        case .watched: return L10n.tierWatched
        }
    }

    /// Ordem das seções escolhida pelo usuário. Leitura defensiva: chave
    /// desconhecida é descartada e tier ausente volta na ordem padrão, então uma
    /// preferência corrompida nunca some com uma seção.
    private var orderedTiers: [Tier] {
        let all: [Tier] = [.safe, .caution, .info, .watched]
        var out: [Tier] = []
        for key in tierOrder.split(separator: ",").map(String.init) {
            if let t = all.first(where: { $0.key == key }), !out.contains(t) { out.append(t) }
        }
        for t in all where !out.contains(t) { out.append(t) }
        return out
    }

    private func saveTierOrder(_ order: [Tier], method: String) {
        tierOrder = order.map(\.key).joined(separator: ",")
        Analytics.uiChanged(kind: "reorder", value: tierOrder, method: method)
    }

    /// Solta `key` sobre `target`: arrastando pra baixo cai depois do alvo, pra
    /// cima cai antes — assim dá pra levar a seção pro topo e pro fim.
    private func moveTier(key: String, onto target: Tier) {
        var order = orderedTiers
        guard let from = order.firstIndex(where: { $0.key == key }),
              let to = order.firstIndex(of: target), from != to else { return }
        let moving = order.remove(at: from)
        order.insert(moving, at: to)
        saveTierOrder(order, method: "drag")
    }

    private func moveTier(_ tier: Tier, by delta: Int) {
        var order = orderedTiers
        guard let from = order.firstIndex(of: tier) else { return }
        let to = from + delta
        guard order.indices.contains(to) else { return }
        order.swapAt(from, to)
        saveTierOrder(order, method: "menu")
    }

    private var collapsedTierKeys: Set<String> {
        Set(collapsedTiers.split(separator: ",").map(String.init))
    }

    /// Grupo recolhido abre sozinho quando ganha item novo (senão o novo fica
    /// escondido sem nenhum sinal).
    private func isExpanded(_ tier: Tier) -> Bool {
        !cleanerQuery.trimmingCharacters(in: .whitespaces).isEmpty || !collapsedTierKeys.contains(tier.key)
            || hasNewItems(tier)
    }

    private func hasNewItems(_ tier: Tier) -> Bool {
        scanner.targets.contains { $0.tier == tier && scanner.isNew($0) }
    }

    private func toggleCollapsed(_ tier: Tier) {
        var keys = collapsedTierKeys
        if keys.contains(tier.key) && hasNewItems(tier) {
            // Aberto só por ter item novo: recolher = dar os novos como vistos.
            Analytics.uiChanged(kind: "collapse", value: tier.key)
            scanner.markSeen(scanner.targets.filter { $0.tier == tier })
            return
        }
        let collapsing = !keys.contains(tier.key)
        Analytics.uiChanged(kind: collapsing ? "collapse" : "expand", value: tier.key)
        if keys.contains(tier.key) { keys.remove(tier.key) } else { keys.insert(tier.key) }
        collapsedTiers = keys.sorted().joined(separator: ",")
    }

    /// Ordena dentro de cada tier (a separação seguro/cuidado/informativo fica).
    private func sortedTargets(_ ts: [CleanTarget]) -> [CleanTarget] {
        switch cleanerSort {
        case .size:
            return ts.sorted { $0.bytes > $1.bytes }
        case .oldest:
            // Sem data medida vai pro fim: não dá pra afirmar que é velho.
            return ts.sorted { ($0.lastModified ?? .distantFuture) < ($1.lastModified ?? .distantFuture) }
        case .name:
            return ts.sorted { $0.displayLabel.localizedStandardCompare($1.displayLabel) == .orderedAscending }
        }
    }

    private func cleanerSortLabel(_ s: CleanerSort) -> String {
        switch s {
        case .size: return L10n.sortSize
        case .oldest: return L10n.sortOldest
        case .name: return L10n.sortName
        }
    }

    /// Situação da branch da worktree: no remoto, ou com commits só locais
    /// (que continuam no repo mesmo removendo a worktree).
    @ViewBuilder
    private func worktreeBranchLabel(_ t: CleanTarget) -> some View {
        if let n = t.worktreeLocalCommits {
            if n == 0 {
                Label(L10n.worktreeBranchPushed, systemImage: "checkmark.icloud")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Label(L10n.worktreeLocalCommits(n), systemImage: "arrow.up.circle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private func growthBadge(_ text: String) -> some View {
        Text(text).font(.caption.bold()).foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Item que entrou na lista desde a última vez que o usuário a viu.
    private var newBadge: some View {
        Text(L10n.newItemBadge).font(.caption2.bold()).foregroundStyle(Color.accentColor)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Color.accentColor.opacity(0.15)).clipShape(Capsule())
            .fixedSize()
    }

    /// Depois de remover worktrees: como trazer de volta (fica até fechar).
    /// Atalho pra quem escaneia e não limpa nada: o tier seguro inteiro em um
    /// clique. Só seleciona e abre a mesma confirmação do botão de excluir —
    /// nada sai do disco sem o usuário confirmar.
    private var showQuickClean: Bool {
        !scanner.scanning && !scanner.deleting && selection.isEmpty && cleanerQuery.isEmpty
            && safeBytes >= Prefs.quickCleanMinBytes
    }

    private var safeBytes: Int64 { safeTargets.reduce(0) { $0 + $1.bytes } }

    static let quickCleanListHeight: CGFloat = 170
    /// Janela: a barra lateral mais a lista com o caminho inteiro de cada item.
    static let windowMinWidth: CGFloat = 1040
    static let windowMinHeight: CGFloat = 640
    static let windowDefaultSize = CGSize(width: 1120, height: 720)
    static let sidebarWidth: CGFloat = 210
    static let inspectorWidth: CGFloat = 290
    static let menuWidth: CGFloat = 360

    /// Recap a convidar na aba de limpeza: de 15/dez a 31/jan, uma vez por ano,
    /// e só se houver limpeza no ano.
    private var recapPromptRecap: YearRecap? {
        guard YearRecap.promptDue(), let r = YearRecap.current(), r.year != recapPromptYear else { return nil }
        return r
    }

    private func yearRecapBanner(_ recap: YearRecap) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").foregroundStyle(.teal)
            Text(L10n.recapReady(recap.year)).font(.callout).bold()
            Spacer()
            Button(L10n.recapOpen) {
                Analytics.yearRecap("opened", trigger: "banner")
                recapPromptYear = recap.year
                yearRecap = recap
            }
            .buttonStyle(.borderedProminent).tint(.teal)
            Button {
                Analytics.yearRecap("prompt_dismissed")
                recapPromptYear = recap.year
            } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(8)
        .background(Color.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .onAppear { Analytics.yearRecap("prompt_shown") }
    }

    private var quickCleanBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield").foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.quickCleanTitle(fmt(safeBytes))).font(.callout).bold()
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L10n.quickCleanSub).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            // Embaixo e na largura toda: ao lado do texto o rótulo saía cortado
            // ("Liberar 17,…") na coluna de `inspectorWidth`, nos 7 idiomas.
            Button {
                Analytics.quickClean("clicked")
                selection = Set(safeTargets.map { $0.id })
                startDeleteConfirmation(source: .quick)
            } label: {
                Text(L10n.quickCleanButton(fmt(safeBytes))).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.green)
            // Confiança antes do clique: o que exatamente sai, item a item.
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { quickCleanListOpen.toggle() }
                if quickCleanListOpen { Analytics.quickClean("list_opened") }
            } label: {
                Label(quickCleanListOpen ? L10n.quickCleanHideList : L10n.quickCleanShowList(safeTargets.count),
                      systemImage: quickCleanListOpen ? "chevron.down" : "chevron.right")
                    .font(.caption)
            }
            .buttonStyle(.plain).foregroundStyle(Color.accentColor)
            if quickCleanListOpen {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(safeTargets.sorted { $0.bytes > $1.bytes }) { t in
                            targetSummaryRow(t)
                        }
                    }
                }
                .frame(height: Self.quickCleanListHeight - 30)
                Text(deletePermanently ? L10n.permanentExplainer : L10n.trashExplainer)
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.green.opacity(0.35)))
        .onAppear { Analytics.quickClean("shown") }
    }

    /// Linha compacta de "o que sai": nome, tamanho e o que é (com o caminho
    /// no hover e Mostrar no Finder no clique direito).
    private func targetSummaryRow(_ t: CleanTarget) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack {
                Text(t.displayLabel).font(.caption).bold().lineLimit(1).truncationMode(.middle)
                Spacer()
                Text(fmt(t.bytes)).font(.caption.monospacedDigit())
            }
            Text(t.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .contentShape(Rectangle())
        .help(t.url.path)
        .contextMenu {
            Button {
                Analytics.infoAction("revealInFinder")
                NSWorkspace.shared.activateFileViewerSelecting([t.url])
            } label: {
                Label(L10n.revealInFinder, systemImage: "magnifyingglass")
            }
        }
    }

    /// Abre o diálogo de confirmação da exclusão com a seleção atual.
    private func startDeleteConfirmation(source: CleanSource = .manual) {
        confirmingSource = source
        Analytics.deleteClicked(mode: deletePermanently ? "permanent" : "trash",
                                itemCount: selection.count)
        let cats = Dictionary(grouping: selectedTargets, by: { $0.category })
            .mapValues { $0.reduce(Int64(0)) { $0 + $1.bytes } }
        Analytics.deleteSelected(byCategory: cats)
        confirming = true
    }

    private var worktreeUndoBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.uturn.backward.circle").foregroundStyle(.blue)
            Text(L10n.worktreeUndoTitle(scanner.worktreeUndo.count))
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(L10n.copyUndoCommands) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(scanner.worktreeUndo.joined(separator: "\n"), forType: .string)
                Analytics.infoAction("worktreeUndoCopied")
            }
            .font(.caption)
            Button { scanner.worktreeUndo = [] } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(8)
        .background(Color.blue.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    /// Cache "velho" = sem toque há mais que o limiar de projeto parado → destaca.
    private func isOldCache(_ date: Date) -> Bool {
        Date().timeIntervalSince(date) >= Double(Prefs.staleThresholdDays) * 86_400
    }

    private func row(_ t: CleanTarget) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: selection.contains(t.id) ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(selection.contains(t.id) ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(t.displayLabel).font(.headline).lineLimit(1)
                    if scanner.isNew(t) { newBadge }
                    if t.tier == .caution {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Spacer()
                    Text(fmt(t.bytes)).font(.headline.monospacedDigit())
                }
                Text(relPath(t.url))
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Text(t.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if let m = t.lastModified {
                    Label(relativeAge(m), systemImage: "clock")
                        .font(.caption).foregroundStyle(isOldCache(m) ? .orange : .secondary)
                }
                if let days = t.staleDays, days >= Prefs.staleThresholdDays {
                    Label(L10n.staleProject(days: days), systemImage: "moon.zzz.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
                if t.unsavedWork {
                    Label(L10n.unsavedWorkNote, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.red)
                }
                if t.isWorktree { worktreeBranchLabel(t) }
                if let g = t.growthNote { growthBadge(g) }
            }
        }
        .padding(10)
        .background(selection.contains(t.id) ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture {
            if selection.contains(t.id) { selection.remove(t.id) } else { selection.insert(t.id) }
        }
        .contextMenu {
            Button {
                Analytics.infoAction("revealInFinder")
                NSWorkspace.shared.activateFileViewerSelecting([t.url])
            } label: {
                Label(L10n.revealInFinder, systemImage: "magnifyingglass")
            }
            if Hibernation.eligible(t, devRoot: HibernationManager.devRoot) {
                Button {
                    selection.remove(t.id)
                    hibernation.hibernate(t, scanner: scanner)
                } label: {
                    Label(L10n.hibernateAction, systemImage: "archivebox")
                }
                .disabled(hibernation.busyPath != nil || scanner.deleting)
                .help(L10n.hibernateHelp)
            }
        }
        .help(t.url.path)   // caminho completo no hover da linha inteira (o path corta na largura)
    }

    // Linha read-only do tier informativo: sem seleção/exclusão, só revela no Finder.
    private func selectedSimBytes() -> Int64 {
        scanner.simulators.filter { simSelection.contains($0.id) }.reduce(0) { $0 + $1.bytes }
    }

    /// Runtime só é selecionável se o simctl permite apagar e nenhum simulador
    /// dele está ligado agora.
    private func runtimeSelectable(_ r: SimRuntime) -> Bool { r.deletable && !r.inUse }

    /// Runtimes (imagens do iOS): ficam fora da pasta CoreSimulator, então
    /// mostram o próprio total. Apagar um deixa os simuladores dele inutilizáveis.
    @ViewBuilder
    private func runtimeList() -> some View {
        let total = scanner.simRuntimes.reduce(Int64(0)) { $0 + $1.bytes }
        let picked = scanner.simRuntimes.filter { runtimeSelection.contains($0.id) }
        let pickedBytes = picked.reduce(Int64(0)) { $0 + $1.bytes }
        let orphaned = picked.reduce(0) { $0 + $1.deviceCount }
        HStack {
            Text(L10n.simRuntimesHeader).font(.caption.bold()).foregroundStyle(.secondary)
            Spacer()
            Text(fmt(total)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        Text(L10n.simRuntimesOutside).font(.caption2).foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
        ForEach(scanner.simRuntimes) { r in
            let selectable = runtimeSelectable(r)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: runtimeSelection.contains(r.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(runtimeSelection.contains(r.id) ? Color.accentColor : .secondary)
                    .opacity(selectable ? 1 : 0.3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.name).font(.caption).lineLimit(1)
                    Text(runtimeSubtitle(r)).font(.caption2)
                        .foregroundStyle(r.lastUsed == nil && selectable ? .orange : .secondary)
                }
                Spacer()
                Text(fmt(r.bytes)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard selectable else { return }
                if runtimeSelection.contains(r.id) { runtimeSelection.remove(r.id) }
                else { runtimeSelection.insert(r.id) }
                confirmingRuntimeSpecificDelete = false
            }
        }
        if confirmingRuntimeSpecificDelete && orphaned > 0 {
            Text(L10n.runtimeDeleteOrphansWarn(orphaned)).font(.caption).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button {
            if confirmingRuntimeSpecificDelete {
                confirmingRuntimeSpecificDelete = false
                Analytics.infoAction("deleteRuntimes")
                let ids = Array(runtimeSelection)
                runtimeSelection.removeAll()
                scanner.deleteRuntimes(ids)
            } else {
                scanner.runtimeSpecificDeleteDone = nil
                confirmingRuntimeSpecificDelete = true
            }
        } label: {
            Label(confirmingRuntimeSpecificDelete
                    ? L10n.deleteSelectedSimsConfirm
                    : L10n.deleteSelectedRuntimes(count: picked.count, size: fmt(pickedBytes)),
                  systemImage: confirmingRuntimeSpecificDelete ? "exclamationmark.triangle.fill" : "trash")
                .font(.caption)
        }
        .buttonStyle(.plain)
        .foregroundStyle(confirmingRuntimeSpecificDelete ? .red : .blue)
        .disabled(runtimeSelection.isEmpty)
        if let r = scanner.runtimeSpecificDeleteDone {
            Text(L10n.runtimesDeleted(ok: r.ok, failed: r.failed, reason: r.reason)).font(.caption)
                .foregroundStyle(r.failed > 0 ? .orange : (r.ok > 0 ? .green : .secondary))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "3 simuladores · usado há 1 dia" / "nunca usado" / "vem com o Xcode".
    private func runtimeSubtitle(_ r: SimRuntime) -> String {
        var parts = [L10n.runtimeDevices(r.deviceCount)]
        if r.inUse { parts.append(L10n.runtimeInUse) }
        else if !r.deletable { parts.append(L10n.runtimeBuiltIn) }
        parts.append(r.lastUsed.map { L10n.runtimeLastUsed(relativeAge($0)) } ?? L10n.runtimeNeverUsed)
        return parts.joined(separator: " · ")
    }

    /// Sub-lista expansível do CoreSimulator: runtimes (imagens do iOS) e cada
    /// simulador com tamanho, seleção múltipla e botões pra apagar os selecionados.
    @ViewBuilder
    private func simulatorList() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider().padding(.vertical, 2)
            if !scanner.simRuntimes.isEmpty {
                runtimeList()
                Divider().padding(.vertical, 2)
            }
            HStack {
                Text(L10n.simDevicesHeader).font(.caption.bold()).foregroundStyle(.secondary)
                Spacer()
                Text(fmt(scanner.simulators.reduce(Int64(0)) { $0 + $1.bytes }))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            if scanner.simulators.isEmpty {
                Text(L10n.simNoneToDelete).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(scanner.simulators) { sim in
                    HStack(spacing: 8) {
                        Image(systemName: simSelection.contains(sim.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(simSelection.contains(sim.id) ? Color.accentColor : .secondary)
                        Text("\(sim.name) · \(sim.runtime)").font(.caption).lineLimit(1)
                        Spacer()
                        Text(fmt(sim.bytes)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if simSelection.contains(sim.id) { simSelection.remove(sim.id) }
                        else { simSelection.insert(sim.id) }
                        confirmingSimSpecificDelete = false
                    }
                }
                Button {
                    if confirmingSimSpecificDelete {
                        confirmingSimSpecificDelete = false
                        Analytics.infoAction("deleteSimulators")
                        let ids = Array(simSelection)
                        simSelection.removeAll()
                        scanner.deleteSimulators(ids)
                    } else {
                        scanner.simSpecificDeleteDone = nil
                        confirmingSimSpecificDelete = true
                    }
                } label: {
                    Label(confirmingSimSpecificDelete
                            ? L10n.deleteSelectedSimsConfirm
                            : L10n.deleteSelectedSims(count: simSelection.count, size: fmt(selectedSimBytes())),
                          systemImage: confirmingSimSpecificDelete ? "exclamationmark.triangle.fill" : "trash")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(confirmingSimSpecificDelete ? .red : .blue)
                .disabled(simSelection.isEmpty)
            }
            if let n = scanner.simSpecificDeleteDone {
                Text(L10n.simsDeleted(n)).font(.caption)
                    .foregroundStyle(n > 0 ? .green : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.leading, 4)
    }

    private func infoRow(_ t: CleanTarget) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: t.tier == .watched ? "eye" : "info.circle")
                .font(.title3).foregroundStyle(t.tier == .watched ? Color.purple : Color.blue)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(t.displayLabel).font(.headline).lineLimit(1)
                    if scanner.isNew(t) { newBadge }
                    Spacer()
                    Text(fmt(t.bytes)).font(.headline.monospacedDigit())
                }
                Text(relPath(t.url))
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Text(t.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if let g = t.growthNote { growthBadge(g) }
                if t.tier == .watched || t.isGitIgnored, let m = t.lastModified {
                    Label(L10n.watchedLastChange(relativeAge(m)), systemImage: "clock")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if t.isWorktree {
                    if let m = t.lastModified {
                        Label(relativeAge(m), systemImage: "clock")
                            .font(.caption).foregroundStyle(isOldCache(m) ? .orange : .secondary)
                    }
                    if let pending = t.worktreePending {
                        Label(pending, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.red)
                    }
                    worktreeBranchLabel(t)
                }
                HStack(spacing: 12) {
                    // A linha de purgeable aponta pro volume (home): revelar
                    // no Finder não diz nada — esconde o botão nesse caso.
                    if t.url != FileManager.default.homeDirectoryForCurrentUser {
                        Button {
                            Analytics.infoAction("revealInFinder")
                            NSWorkspace.shared.activateFileViewerSelecting([t.url])
                        } label: {
                            Label(L10n.revealInFinder, systemImage: "magnifyingglass").font(.caption)
                        }
                        .buttonStyle(.plain).foregroundStyle(.blue)
                    }
                    watchButton(t)

                    // Ação especial do CoreSimulator: 1 clique arma, 2º executa
                    // (simctl delete unavailable é irreversível).
                    if t.url.path.hasSuffix("Developer/CoreSimulator") {
                        Button {
                            if confirmingSimDelete {
                                confirmingSimDelete = false
                                Analytics.infoAction("deleteOldSims")
                                scanner.deleteUnavailableSimulators()
                            } else {
                                scanner.simDeleteDone = nil   // limpa feedback antigo
                                confirmingSimDelete = true
                            }
                        } label: {
                            Label(confirmingSimDelete ? L10n.deleteOldSimsConfirm : L10n.deleteOldSims,
                                  systemImage: confirmingSimDelete ? "exclamationmark.triangle.fill" : "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(confirmingSimDelete ? .red : .blue)
                    }

                    // Runtimes de simulador não usados (imagens de iOS) — 2 cliques.
                    if t.url.path.hasSuffix("Developer/CoreSimulator") {
                        Button {
                            if confirmingRuntimeDelete {
                                confirmingRuntimeDelete = false
                                Analytics.infoAction("deleteUnusedRuntimes")
                                scanner.deleteUnusedRuntimes()
                            } else {
                                scanner.runtimeDeleteDone = nil
                                confirmingRuntimeDelete = true
                            }
                        } label: {
                            Label(confirmingRuntimeDelete ? L10n.deleteRuntimesConfirm : L10n.deleteRuntimes,
                                  systemImage: confirmingRuntimeDelete ? "exclamationmark.triangle.fill" : "cpu")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(confirmingRuntimeDelete ? .red : .blue)
                    }

                    // Sub-lista de simuladores individuais (apagar específicos).
                    if t.url.path.hasSuffix("Developer/CoreSimulator") {
                        Button {
                            showSimList.toggle()
                            if showSimList {
                                Analytics.infoAction("showSimulators")
                                scanner.loadSimulators()
                            }
                        } label: {
                            Label(L10n.showSimulators,
                                  systemImage: showSimList ? "chevron.down" : "chevron.right")
                                .font(.caption)
                        }
                        .buttonStyle(.plain).foregroundStyle(.blue)
                    }

                    // Recuperar espaço preso por snapshots locais do TM — 2 cliques.
                    if t.canThinSnapshots {
                        Button {
                            if confirmingThinSnapshots {
                                confirmingThinSnapshots = false
                                Analytics.infoAction("thinSnapshots")
                                scanner.thinLocalSnapshots()
                            } else {
                                confirmingThinSnapshots = true
                            }
                        } label: {
                            Label(confirmingThinSnapshots ? L10n.thinSnapshotsConfirm : L10n.thinSnapshots,
                                  systemImage: confirmingThinSnapshots ? "exclamationmark.triangle.fill" : "clock.arrow.circlepath")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(confirmingThinSnapshots ? .red : .blue)
                    }

                    // Esvaziar a Lixeira de verdade — 2 cliques (irreversível).
                    if t.url.lastPathComponent == ".Trash" {
                        Button {
                            if confirmingEmptyTrash {
                                confirmingEmptyTrash = false
                                Analytics.infoAction("emptyTrash")
                                scanner.emptyTrash()
                            } else {
                                scanner.trashEmptiedBytes = nil
                                confirmingEmptyTrash = true
                            }
                        } label: {
                            Label(confirmingEmptyTrash ? L10n.emptyTrashConfirm : L10n.emptyTrash,
                                  systemImage: confirmingEmptyTrash ? "exclamationmark.triangle.fill" : "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(confirmingEmptyTrash ? .red : .blue)
                    }
                }
                .padding(.top, 2)
                // Feedback do simctl: sem isso, quando não há indisponível o
                // clique não muda nada e parece quebrado.
                if t.url.path.hasSuffix("Developer/CoreSimulator"), let n = scanner.simDeleteDone {
                    Text(n > 0 ? L10n.simDeleted(n) : L10n.simNoneToDelete)
                        .font(.caption)
                        .foregroundStyle(n > 0 ? .green : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if t.url.path.hasSuffix("Developer/CoreSimulator"), let n = scanner.runtimeDeleteDone {
                    Text(n > 0 ? L10n.runtimesDeleted(n) : L10n.runtimesNoneToDelete)
                        .font(.caption)
                        .foregroundStyle(n > 0 ? .green : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if t.url.path.hasSuffix("Developer/CoreSimulator"), showSimList {
                    simulatorList()
                }
                if t.url.lastPathComponent == ".Trash", let freed = scanner.trashEmptiedBytes {
                    Text(L10n.trashEmptied(fmt(freed)))
                        .font(.caption)
                        .foregroundStyle(freed > 0 ? .green : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .background(Color.blue.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var footer: some View {
        VStack(spacing: 8) {
            HStack {
                Text(L10n.selectLabel)
                    .font(.caption).foregroundStyle(.secondary)
                Button(L10n.selectSafe) {
                    selection = Set(scanner.targets.filter { $0.tier == .safe }.map { $0.id })
                }
                .help(L10n.selectSafeHelp)
                if !staleTargets.isEmpty {
                    Button(L10n.selectStale) {
                        selection = Set(staleTargets.map { $0.id })
                    }
                    .help(L10n.selectStaleHelp)
                }
                Button {
                    selection.removeAll()
                } label: {
                    Image(systemName: "xmark.circle")
                }
                .help(L10n.clearSelection)
                .disabled(selection.isEmpty)
                Spacer()
                if scanner.deleting {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(L10n.cleaningProgress(done: scanner.deletingDone,
                                                   total: scanner.deletingTotal))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        startDeleteConfirmation()
                    } label: {
                        Text(selection.isEmpty ? L10n.delete : L10n.deleteWithSize(fmt(selectedBytes)))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(selection.isEmpty)
                }
            }
        }
    }

    // MARK: janela (2.0): barra lateral, abas e painel da barra de menu

    private var windowLayout: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: Self.sidebarWidth)
            Divider()
            VStack(spacing: 0) {
                windowToolbar
                Divider()
                paneContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private static let navItems: [(Pane, String)] = [
        (.cleaner, "sparkles"), (.map, "chart.pie"), (.duplicates, "doc.on.doc"),
        (.uninstall, "square.grid.2x2"), (.startup, "power"),
        (.processes, "waveform.path.ecg"), (.stats, "clock.arrow.circlepath"),
    ]

    private func paneTitle(_ p: Pane) -> String {
        switch p {
        case .cleaner: return L10n.paneCleaner
        case .map: return L10n.paneMap
        case .duplicates: return L10n.paneDuplicates
        case .uninstall: return L10n.paneUninstall
        case .startup: return L10n.paneStartup
        case .processes: return L10n.paneProcesses
        case .stats: return L10n.paneStats
        case .settings: return L10n.settingsTitle
        }
    }

    /// Disco no topo, as abas, e embaixo Ajustes e a pergunta de feedback.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            diskSummary(big: 22)
                .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 12)
            ForEach(Self.navItems, id: \.0) { item in
                navButton(item.0, icon: item.1,
                          badge: item.0 == .cleaner && !scanner.targets.isEmpty ? "\(scanner.targets.count)"
                              : item.0 == .processes && !processes.items.isEmpty ? "\(processes.items.count)" : nil)
            }
            Spacer(minLength: 8)
            Divider().padding(.bottom, 4)
            navButton(.settings, icon: "gearshape", badge: nil)
            Button {
                Analytics.feedbackOpened(from: "sidebar")
                showFeedback = true
            } label: {
                Label(L10n.feedbackCta, systemImage: "bubble.left")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6).padding(.horizontal, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(.teal)
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.primary.opacity(0.04))
    }

    private func navButton(_ target: Pane, icon: String, badge: String?) -> some View {
        let on = pane == target
        return Button { pane = target } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 18)
                Text(paneTitle(target)).lineLimit(1)
                Spacer(minLength: 4)
                if let badge {
                    Text(badge).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 13, weight: on ? .semibold : .regular))
            .padding(.vertical, 6).padding(.horizontal, 10)
            .background(on ? Color.primary.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(on ? Color.primary : Color.primary.opacity(0.85))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var windowToolbar: some View {
        HStack(spacing: 10) {
            Text(paneTitle(pane)).font(.title2.bold())
            if pane == .cleaner {
                if let d = scanner.lastScan {
                    Text(L10n.updatedAt(d.formatted(date: .omitted, time: .shortened)))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if scanner.scanning || scanner.deleting || scanner.scanProgress != nil {
                    ProgressView().controlSize(.small)
                }
                // Enquanto o scan roda (inclusive depois que o watchdog liberou a UI),
                // diz que a lista ainda pode mudar, em vez de parecer concluída.
                if let p = scanner.scanProgress, p.total > 0 {
                    Text(L10n.scanProgress(done: p.done, total: p.total))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if pane == .cleaner {
                Button { scanner.scan(trigger: "button") } label: {
                    Label(L10n.rescan, systemImage: "arrow.clockwise")
                }
                .disabled(scanner.scanning || scanner.deleting)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder
    private var paneContent: some View {
        switch pane {
        case .cleaner: cleanerWindow
        case .map:
            DiskMapView(mapper: mapper, targets: scanner.targets, wide: true) { query in
                cleanerQuery = query
                pane = .cleaner
            }
            .padding(20)
        case .duplicates: DuplicatesView(scanner: duplicates).padding(20)
        case .uninstall: UninstallView(scanner: uninstaller).padding(20)
        case .startup: StartupView(scanner: startup).padding(20)
        case .processes: DevProcessesView(manager: processes).padding(20)
        case .stats:
            StatsView(account: account, forecast: scanner.forecast, openYearRecap: { yearRecap = $0 })
                .padding(20)
        case .settings: settingsWindow
        }
    }

    /// A lista com o caminho inteiro de cada item à esquerda; à direita, o que
    /// dá para fazer agora (liberar o seguro, pastas de projeto, automático).
    private var cleanerWindow: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) { listSection }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !scanner.worktreeUndo.isEmpty { worktreeUndoBanner }
                        if showQuickClean { quickCleanBanner }
                        projectFoldersCard
                        watchedFoldersCard
                        autoCleanStatus
                            .padding(10)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                        if let recap = recapPromptRecap { yearRecapBanner(recap) }
                    }
                    .padding(16)
                }
                .frame(width: Self.inspectorWidth)
            }
            Divider()
            footer.padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

    /// Barra de menu: o essencial num relance. O app completo fica na janela.
    private var menuPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text(AppInfo.name).font(.headline)
                Spacer()
                if scanner.scanning || scanner.deleting || scanner.scanProgress != nil {
                    ProgressView().controlSize(.small)
                }
                if let d = scanner.lastScan {
                    Text(L10n.updatedAt(d.formatted(date: .omitted, time: .shortened)))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            diskSummary(big: 26)
            if scanner.deleting {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(L10n.cleaningProgress(done: scanner.deletingDone, total: scanner.deletingTotal))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if showQuickClean {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.quickCleanTitle(fmt(safeBytes))).font(.callout.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        Analytics.quickClean("clicked")
                        selection = Set(safeTargets.map { $0.id })
                        startDeleteConfirmation(source: .quick)
                    } label: {
                        Text(L10n.quickCleanButton(fmt(safeBytes))).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).tint(.green)
                }
                .padding(10)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.green.opacity(0.35)))
            }
            if !processes.items.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg").foregroundStyle(.orange)
                    Text(L10n.menuRunning(count: processes.items.count,
                                          size: fmt(processes.items.reduce(Int64(0)) { $0 + $1.footprint })))
                        .font(.caption).lineLimit(2)
                    Spacer(minLength: 4)
                    Button(L10n.menuSee) { open(.processes) }.buttonStyle(.link).font(.caption)
                }
            }
            autoCleanStatus
            Button {
                Analytics.uiChanged(kind: "menu", value: "open_window")
                open(.cleaner)
            } label: {
                Text(L10n.menuOpenApp).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.teal).controlSize(.large)
            Divider()
            HStack(spacing: 12) {
                Button(L10n.settingsTitle) { openSettings() }.buttonStyle(.link)
                Button(L10n.feedbackCta) {
                    Analytics.feedbackOpened(from: "menu")
                    router.openFeedback = true
                    openMainWindow()
                }
                .buttonStyle(.link)
                Spacer()
                Button(L10n.quit) { NSApp.terminate(nil) }
            }
            .font(.caption)
        }
        .padding(14)
    }

    private func tildePath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path == home || path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// "Observar" numa pasta informativa / "Parar de observar" numa observada.
    /// Arquivo solto e a linha do purgeable (aponta pra home) não têm o botão.
    @ViewBuilder private func watchButton(_ t: CleanTarget) -> some View {
        let home = FileManager.default.homeDirectoryForCurrentUser
        if t.tier == .watched {
            Button { stopWatching(t.url.path) } label: {
                Label(L10n.watchedStop, systemImage: "eye.slash").font(.caption)
            }
            .buttonStyle(.plain).foregroundStyle(.blue)
        } else if t.tier == .info, !t.isWorktree, WatchedFolders.isAllowed(t.url, home: home),
                  !watchedPaths.contains(t.url.resolvingSymlinksInPath().path) {
            Button { watch([t.url], from: "row") } label: {
                Label(L10n.watchedStart, systemImage: "eye").font(.caption)
            }
            .buttonStyle(.plain).foregroundStyle(.blue)
        }
    }

    private func watch(_ urls: [URL], from: String) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var notice: String? = nil
        var added = 0, duplicate = false
        for u in urls {
            switch WatchedFolders.add(u, home: home) {
            case .added: added += 1
            case .duplicate: duplicate = true
            case .refused: notice = L10n.watchedRefused
            case .full: notice = L10n.watchedFull(WatchedFolders.maxFolders)
            }
        }
        watchedNotice = notice
        watchedPaths = WatchedFolders.paths()
        Analytics.uiChanged(kind: "watched_folders", value: added > 0 ? "added" : (notice == nil && duplicate ? "duplicate" : "refused"), method: from)
        if added > 0 { scanner.refreshWatched() }
    }

    private func stopWatching(_ path: String) {
        WatchedFolders.remove(path)
        watchedPaths = WatchedFolders.paths()
        watchedNotice = nil
        Analytics.uiChanged(kind: "watched_folders", value: "removed")
        scanner.targets.removeAll { $0.tier == .watched && $0.url.path == path }
    }

    private func chooseWatchedFolders() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.watchedStart
        guard panel.runModal() == .OK else { return }
        watch(panel.urls, from: "card")
    }

    /// Pastas que o usuário quer acompanhar: escolhe aqui, aparecem numa seção
    /// própria da lista, só com tamanho e quanto mudou na semana.
    private var watchedFoldersCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "eye")
                    .font(.system(size: 14)).foregroundStyle(.purple)
                    .frame(width: 28, height: 28)
                    .background(Color.purple.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.watchedLabel).font(.callout.bold())
                    Text(L10n.watchedCardText).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !watchedPaths.isEmpty {
                Text(watchedPaths.map { tildePath($0) }.joined(separator: "  ·  "))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2).truncationMode(.middle)
            }
            if let watchedNotice {
                Text(watchedNotice).font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { chooseWatchedFolders() } label: {
                Label(L10n.watchedAdd, systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered).tint(.purple)
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.10)))
    }

    /// Onde a limpeza procura builds, à vista: quem guarda os projetos fora de
    /// ~/Development precisa ver que dá para acrescentar a pasta (o botão ficava
    /// no fim do rodapé, embaixo de todos os ajustes).
    private var projectFoldersCard: some View {
        let searched = projectFolders.filter { !$0.excluded }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "folder.badge.gearshape")
                    .font(.system(size: 14)).foregroundStyle(.teal)
                    .frame(width: 28, height: 28)
                    .background(Color.teal.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(L10n.projectFoldersLabel).font(.callout.bold())
                        Spacer()
                        Button(L10n.projectFoldersManage) { openSettings("pastas") }
                            .buttonStyle(.link).font(.caption)
                    }
                    Text(L10n.projectFoldersCardText(searched.count))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !searched.isEmpty {
                Text(searched.map { tildePath($0.url.path) }.joined(separator: "  ·  "))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2).truncationMode(.middle)
            }
            if projectFolderRefused {
                Text(L10n.projectFolderRefused).font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { addProjectFolderFromCard() } label: {
                Label(L10n.projectFoldersEdit, systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.teal)
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.10)))
    }

    /// A limpeza automática numa linha; a configuração fica nos Ajustes.
    private var autoCleanStatus: some View {
        HStack(spacing: 6) {
            Image(systemName: "bolt.fill").font(.caption)
                .foregroundStyle(autoCleanEnabled ? Color.teal : Color.secondary)
            Text(autoCleanStatusText).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            Spacer(minLength: 4)
            Button(L10n.settingsAdjust) { openSettings("auto") }
                .buttonStyle(.link).font(.caption)
        }
    }

    private var autoCleanStatusText: String {
        guard autoCleanEnabled else { return L10n.autoCleanStatusOff }
        let when: String
        switch autoCleanTrigger {
        case "startofday": when = L10n.autoCleanStartOfDay
        case "xcode": when = L10n.autoCleanXcode
        case "weekly": when = L10n.autoCleanWeekly
        case "lowdisk": when = L10n.autoCleanLowDisk
        default: when = L10n.autoCleanEndOfDay
        }
        var text = "\(L10n.settingsAutoClean): \(when)"
        if autoCleanLastCleanTs > 0 {
            text += " · " + L10n.autoCleanLastShort(
                date: Date(timeIntervalSince1970: autoCleanLastCleanTs).formatted(date: .abbreviated, time: .shortened),
                size: fmt(Int64(autoCleanLastBytes)))
        }
        return text
    }

    /// Ajustes na janela: duas colunas, tudo à vista sem rolar numa tela comum.
    private var settingsWindow: some View {
        ScrollViewReader { proxy in
            ScrollView {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 16) {
                        settingsSection(L10n.projectFoldersLabel) {
                            Text(L10n.projectFoldersSubtitle)
                                .font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if projectFolders.isEmpty {
                                Text(L10n.projectFoldersNone).font(.callout).foregroundStyle(.secondary)
                            } else {
                                ForEach(projectFolders) { f in projectFolderRow(f) }
                            }
                            if projectFolderRefused {
                                Text(L10n.projectFolderRefused)
                                    .font(.caption).foregroundStyle(.orange)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Button { addProjectFolder() } label: {
                                Label(L10n.projectFoldersAdd, systemImage: "plus")
                            }
                        }
                        .id("pastas")
                        settingsSection(L10n.settingsAutoClean) {
                            Toggle(L10n.autoCleanToggle, isOn: $autoCleanEnabled).toggleStyle(.checkbox)
                            if autoCleanEnabled { autoCleanConfig }
                        }
                        .id("auto")
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 16) {
                        settingsSection(L10n.settingsAlerts) {
                            HStack(spacing: 6) {
                                Toggle(L10n.notifyBelow, isOn: $notifyEnabled).toggleStyle(.checkbox)
                                Picker("", selection: $notifyThreshold) {
                                    Text("5%").tag(0.05)
                                    Text("10%").tag(0.10)
                                    Text("15%").tag(0.15)
                                    Text("20%").tag(0.20)
                                }
                                .labelsHidden().frame(width: 66)
                                .disabled(!notifyEnabled)
                                Spacer()
                            }
                            HStack(spacing: 6) {
                                Toggle(L10n.worktreeReminderToggle, isOn: $worktreeReminderEnabled)
                                    .toggleStyle(.checkbox)
                                Picker("", selection: $worktreeIdleDays) {
                                    ForEach([1, 3, 7, 14, 30], id: \.self) { Text(L10n.daysShort($0)).tag($0) }
                                }
                                .labelsHidden().frame(width: 80)
                                Spacer()
                            }
                            .help(L10n.worktreeIdleHelp)
                        }
                        settingsSection(L10n.settingsGeneral) {
                            HStack {
                                Text(L10n.languageLabel)
                                Picker("", selection: $language) {
                                    Text(L10n.langSystem).tag("system")
                                    Text("Português").tag("pt")
                                    Text("English").tag("en")
                                    Text("Español").tag("es")
                                    Text("Français").tag("fr")
                                    Text("Deutsch").tag("de")
                                    Text("简体中文").tag("zh")
                                    Text("한국어").tag("ko")
                                }
                                .labelsHidden().pickerStyle(.menu).fixedSize()
                                Spacer()
                            }
                            Toggle(L10n.openAtLogin, isOn: $launchAtLogin)
                                .toggleStyle(.checkbox)
                                .onChange(of: launchAtLogin) { _, on in setLoginItem(on) }
                            if updater.isAvailable {
                                HStack {
                                    Toggle(L10n.autoUpdateToggle,
                                           isOn: Binding(get: { updater.autoCheck }, set: { updater.setAuto($0) }))
                                        .toggleStyle(.checkbox)
                                    Spacer()
                                    Button(L10n.checkNow) { updater.check() }
                                        .buttonStyle(.link)
                                }
                            }
                        }
                        settingsSection(L10n.settingsAbout) {
                            Text("\(AppInfo.name) \(AppInfo.version) (\(AppInfo.build))")
                                .font(.callout).foregroundStyle(.secondary)
                            HStack(spacing: 16) {
                                Button {
                                    Analytics.feedbackOpened(from: "settings")
                                    showFeedback = true
                                } label: {
                                    Label(L10n.feedbackCta, systemImage: "bubble.left").font(.callout)
                                }
                                .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                                Button {
                                    scanner.lastFreedBytes = 0
                                    pixCopied = false
                                    manualSupport = true
                                    showSupport = true
                                } label: {
                                    Label(L10n.supportCta, systemImage: "heart").font(.callout)
                                }
                                .buttonStyle(.plain).foregroundStyle(.pink)
                            }
                            Button(L10n.quit) { NSApp.terminate(nil) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .padding(20)
            }
            .onAppear { scrollToAnchor(proxy) }
            .onChange(of: router.settingsAnchor) { _, _ in scrollToAnchor(proxy) }
        }
    }

    private func scrollToAnchor(_ proxy: ScrollViewProxy) {
        guard let a = router.settingsAnchor else { return }
        proxy.scrollTo(a, anchor: .top)
        router.settingsAnchor = nil
    }

    private func settingsSection<Content: View>(_ title: String,
                                                @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) { content() }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

// MARK: - Updater (Sparkle)

/// Wrapper do Sparkle. Só ativa quando rodando como app empacotado — o make-app.sh
/// injeta `SUFeedURL`/`SUPublicEDKey` no Info.plist. Em `swift run` (dev) fica inerte,
/// então o fluxo de desenvolvimento não depende de chave nenhuma.
final class Updater: ObservableObject {
    @Published private(set) var isAvailable = false
    @Published var autoCheck = false
    private let controller: SPUStandardUpdaterController?
    /// Delegate só de analytics (o Sparkle guarda referência fraca).
    private let delegate = UpdateAnalytics()

    init() {
        if Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            let c = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: delegate, userDriverDelegate: nil)
            controller = c
            isAvailable = true
            autoCheck = c.updater.automaticallyChecksForUpdates
        } else {
            controller = nil
        }
    }

    func check() { controller?.checkForUpdates(nil) }

    func setAuto(_ on: Bool) {
        controller?.updater.automaticallyChecksForUpdates = on
        autoCheck = on
    }
}

// MARK: - App

/// Ponte AppDelegate → SwiftUI: o delegate não tem acesso ao `openWindow` do
/// environment, então ele marca o pedido aqui e a `MenuBarLabel` (view
/// sempre-viva do status item) abre a janela.
final class MainWindowRequester: ObservableObject {
    static let shared = MainWindowRequester()
    @Published var pending = false
}

/// Mostra a janela principal no desktop (com ícone no Dock e foco).
@MainActor
func presentMainWindow(using openWindow: OpenWindowAction) {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    openWindow(id: AppInfo.mainWindowID)
}

/// Mostra a janela "Discos" (mesma transição de política do Dock).
@MainActor
func presentVolumesWindow(using openWindow: OpenWindowAction) {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    openWindow(id: AppInfo.volumesWindowID)
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // menu bar only, sem dock
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { Analytics.notificationPermission(granted: granted) }
        }
        Analytics.bootstrap()
        HealthMonitor.shared.start()
        PriceFeed.refreshIfDue()
        // Marca "rodando": se ainda estiver lá no próximo launch, o app não
        // fechou normalmente (travou, foi forçado a sair, Mac desligou).
        let d = UserDefaults.standard
        if let previous = d.string(forKey: Prefs.runningVersion) {
            Analytics.uncleanExit(previousVersion: previous)
        }
        d.set(AppInfo.version, forKey: Prefs.runningVersion)

        // Launch manual (Finder/Launchpad/Spotlight): abre a janela no desktop,
        // porque o ícone na barra de menu pode estar escondido/lotado.
        // Login automático continua discreto (só barra de menu).
        if !launchedAsLoginItem {
            MainWindowRequester.shared.pending = true
        }

        // Quando a janela principal fecha, volta a ser só menu bar (sem Dock).
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowWillClose(_:)),
            name: NSWindow.willCloseNotification, object: nil)

        // Sessão de uso (analytics): começa quando um painel/janela nosso vira
        // a janela ativa e termina quando nenhum é mais. Vale pro popover da
        // barra de menus e pras janelas.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                     NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(focusChanged(_:)), name: name, object: nil)
        }
    }

    /// Reavalia logo depois (a troca de foco entre duas janelas nossas passa por
    /// um instante sem janela ativa: não pode fechar e reabrir a sessão).
    @objc private func focusChanged(_ note: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            let inUse = NSApp.isActive && NSApp.windows.contains { $0.isKeyWindow && $0.isVisible }
            if inUse { Analytics.uiOpened() } else { Analytics.uiClosed() }
            NotificationCenter.default.post(name: .harboflyUIInUse, object: nil, userInfo: ["inUse": inUse])
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Analytics.uiClosed()
        UserDefaults.standard.removeObject(forKey: Prefs.runningVersion)
    }

    /// Usuário "abriu" o app de novo com ele já rodando: mostra a janela.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainWindowRequester.shared.pending = true
        return false
    }

    @objc private func windowWillClose(_ note: Notification) {
        guard let id = (note.object as? NSWindow)?.identifier?.rawValue,
              id.hasPrefix(AppInfo.mainWindowID) || id.hasPrefix(AppInfo.volumesWindowID)
        else { return }
        // Só volta a ser só-barra-de-menu quando não sobrou janela nossa aberta.
        let ours = NSApp.windows.contains { w in
            guard w.isVisible, w != note.object as? NSWindow,
                  let wid = w.identifier?.rawValue else { return false }
            return wid.hasPrefix(AppInfo.mainWindowID) || wid.hasPrefix(AppInfo.volumesWindowID)
        }
        if !ours { NSApp.setActivationPolicy(.accessory) }
    }

    /// Clicar no lembrete de worktrees abre a janela com a lista (as outras
    /// notificações seguem como antes).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        if id == DiskScanner.worktreeReminderID {
            DispatchQueue.main.async {
                Analytics.worktreeReminder("opened")
                MainWindowRequester.shared.pending = true
            }
        } else {
            let kind = id == "harbofly.lowspace" ? "disk_low"
                : id == "harbofly.autoclean" ? "autoclean"
                : id == DiskForecast.notificationID ? "disk_forecast" : "other"
            DispatchQueue.main.async { Analytics.notification(kind, "opened") }
        }
        completionHandler()
    }

    /// true quando o launch veio do login item (SMAppService), não do usuário.
    private var launchedAsLoginItem: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == AEEventID(kAEOpenApplication)
            && event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
                == OSType(keyAELaunchedAsLogInItem)
    }
}

/// Ícone da barra de menu. Por ser a única view viva desde o launch, também é
/// quem executa os pedidos de abrir a janela principal (ver MainWindowRequester).
struct MenuBarLabel: View {
    @ObservedObject var scanner: DiskScanner
    @ObservedObject private var requester = MainWindowRequester.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: warn ? "internaldrive.fill" : "internaldrive")
            if let pct = freePct { Text("\(pct)%").monospacedDigit() }
        }
        .onAppear { openIfPending(); scanner.refreshDiskSpace() }
        .onChange(of: requester.pending) { _, _ in openIfPending() }
    }

    /// % de espaço livre pro label (nil antes da 1ª medição).
    private var freePct: Int? {
        guard scanner.totalBytes > 0 else { return nil }
        return Int((Double(scanner.freeBytes) / Double(scanner.totalBytes) * 100).rounded())
    }

    /// Vigia em alerta: disco baixo OU há crescimento suspeito detectado.
    private var warn: Bool {
        (scanner.totalBytes > 0 && Double(scanner.freeBytes) / Double(scanner.totalBytes) < 0.1)
            || scanner.growthCount > 0
    }

    private func openIfPending() {
        guard requester.pending else { return }
        requester.pending = false
        presentMainWindow(using: openWindow)
    }
}

@main
enum Main {
    static func main() {
        // Modo CLI: `harbofly scan|clean|version` (symlink do Homebrew ou o
        // binário dentro do .app chamado direto). Args desconhecidos (flags
        // do Finder/Xcode etc.) seguem pro app normal.
        let args = Array(CommandLine.arguments.dropFirst())
        if let cmd = args.first, CLI.commands.contains(cmd) {
            CLI.attachAppDefaults()
            let code = CLI.run(args)
            Analytics.cliRun(command: CLI.canonicalName(cmd), exitCode: code)
            exit(code)
        }
        HarboflyApp.main()
    }
}

struct HarboflyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var scanner = DiskScanner()
    @StateObject private var updater = Updater()
    // Compartilhado entre as duas cenas: preserva o resultado do scan de
    // duplicatas ao alternar barra de menu ↔ janela.
    @StateObject private var duplicates = DuplicateScanner()
    @StateObject private var uninstaller = AppUninstaller()
    @StateObject private var startup = StartupManager()
    @StateObject private var processes = DevProcessesManager()
    @StateObject private var account = AccountManager()
    // Também compartilhados entre as cenas: fechar e reabrir a janela "Discos"
    // não joga fora o resultado de uma varredura que levou minutos.
    @StateObject private var volumeIndexer = VolumeIndexer()
    @StateObject private var crossVolume = CrossVolumeScanner()

    var body: some Scene {
        MenuBarExtra {
            ContentView(scanner: scanner, updater: updater, duplicates: duplicates, uninstaller: uninstaller, startup: startup, processes: processes, account: account, layout: .menuBar)
        } label: {
            MenuBarLabel(scanner: scanner)
        }
        .menuBarExtraStyle(.window)

        Window(AppInfo.name, id: AppInfo.mainWindowID) {
            // Tamanho da janela, não do conteúdo: trocar de aba não redimensiona
            // mais. Com .fixedSize() e .contentSize juntos, cada aba de altura
            // diferente deixava um vão e uma sombra errada por um instante
            // (issue #1, siepmann).
            ContentView(scanner: scanner, updater: updater, duplicates: duplicates, uninstaller: uninstaller, startup: startup, processes: processes, account: account, layout: .window)
        }
        .defaultSize(ContentView.windowDefaultSize)
        .windowResizability(.contentMinSize)

        // Janela "Discos": redimensionável de propósito — aqui a lista pode ter
        // dezenas de milhares de linhas.
        Window(L10n.volumesTitle, id: AppInfo.volumesWindowID) {
            VolumesView(indexer: volumeIndexer, cross: crossVolume)
        }
        .defaultSize(width: 1100, height: 700)
    }
}

/// Padrões de pasta de atualização baixada de apps (Squirrel.Mac / electron-updater).
enum AppUpdaterCache {
    static let shipItSuffix = ".ShipIt"
    static let electronUpdaterSuffix = "-updater"

    static func matches(_ name: String) -> Bool {
        name.hasSuffix(shipItSuffix) || name.hasSuffix(electronUpdaterSuffix)
    }

    /// O instalador do Squirrel (processo `ShipIt`) está rodando = uma
    /// atualização está sendo aplicada agora; não mexer nas pastas dele.
    /// Na dúvida (pgrep falhou), trata como ocupado.
    static func shipItRunning() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-x", "ShipIt"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return true }
        p.waitUntilExit()
        return p.terminationStatus != 1   // 1 = nenhum processo encontrado
    }
}
