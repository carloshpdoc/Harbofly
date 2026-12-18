import Foundation

/// Analytics anônimo via GA4 Measurement Protocol, sempre ligado (sem dado pessoal).
///
/// Sem SDK: cada evento é um POST HTTPS pro Google Analytics feito pelo próprio
/// app (você lê exatamente o que sai, aqui no source). Sem conta, sem login,
/// sem IDFA. O identificador é um `client_id` aleatório gerado e guardado
/// localmente — não liga a nenhuma pessoa.
///
/// Filosofia Apple — o que NUNCA sai do app no conteúdo dos eventos:
/// e-mail, nome, hostname, caminhos, nem nomes de projeto. (O IP chega ao
/// Google como em qualquer requisição HTTPS; não é enviado como dado.)
/// Categorias passam por `AnalyticsCategory.sanitize` (lista de permitidos).
/// Só nomes de evento, categorias genéricas de cache (DerivedData,
/// node_modules, Homebrew…) e métricas numéricas agregáveis.
///
/// Sempre ligado (desde a 1.17): os dados são só de uso, anônimos e auditáveis,
/// e servem pra evoluir o produto. Exceção: o bundle de demonstração
/// (`app.harbofly.demo`, usado pra gravar vídeos) nunca envia, pra não poluir
/// as métricas. Enquanto o `GA4Config` estiver com placeholder, tudo fica inerte.
enum Analytics {
    private(set) static var started = false

    // Identidade anônima e sessão (exigências do Measurement Protocol).
    private static let clientKey = "hf.analytics.clientID"
    private static var clientID: String = {
        let d = UserDefaults.standard
        if let existing = d.string(forKey: clientKey) { return existing }
        let id = UUID().uuidString
        d.set(id, forKey: clientKey)
        return id
    }()
    private static var sessionID = "0"

    /// Propriedades do usuário (device/locale) — coletadas 1x no start() e
    /// anexadas a cada evento. Só metadados NÃO-identificáveis do próprio device
    /// (idioma, país, versão do macOS, modelo, tema), no espírito do TelemetryDeck.
    /// Nunca IP nem geolocalização — o país vem do `Locale` que o user configurou.
    static var userProps: [String: [String: String]] = [:]

    /// Só envia quando o GA4Config foi preenchido com valores reais.
    private static var configured: Bool {
        !GA4Config.measurementID.isEmpty && !GA4Config.measurementID.contains("XXXX")
            && !GA4Config.apiSecret.isEmpty && !GA4Config.apiSecret.contains("REPLACE")
    }
    private static var endpoint: URL? {
        guard configured else { return nil }
        return URL(string: "https://www.google-analytics.com/mp/collect?measurement_id=\(GA4Config.measurementID)&api_secret=\(GA4Config.apiSecret)")
    }

    // MARK: ativação

    /// Bundle de demonstração (gravação de vídeos): nunca envia.
    private static let demoBundleID = "app.harbofly.demo"

    /// Sempre ligado, exceto no bundle de demonstração.
    static var enabled: Bool {
        Bundle.main.bundleIdentifier != demoBundleID
    }

    /// Canal: produção só no bundle oficial. O bundle de teste e builds locais
    /// mandam pra mesma propriedade, mas marcados (filtrar `env = prod`).
    static let productionBundleID = "app.harbofly"
    static var env: String {
        let prod = AppInfo.bundleID == productionBundleID
        if isCLI { return prod ? "cli" : "cli_dev" }
        return prod ? "prod" : "dev"
    }
    private static var isCLI = false

    /// CLI: 1 evento por comando (`cli_run`), sem caminhos nem argumentos.
    /// Respeita a convenção de CLI: DO_NOT_TRACK=1 ou HARBOFLY_NO_ANALYTICS=1.
    static func cliRun(command: String, exitCode: Int32,
                       environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard enabled, !cliOptedOut(environment) else { return }
        isCLI = true
        started = true
        sessionID = String(Int(Date().timeIntervalSince1970))
        guard configured else { return }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        userProps = ["app_version": ["value": AppInfo.version], "channel": ["value": "cli"],
                     "os_version": ["value": "\(os.majorVersion).\(os.minorVersion)"]]
        signal("cli_run", parameters: ["name": command, "state": exitCode == 0 ? "ok" : "exit_\(exitCode)"],
               background: true, waitForDelivery: true)
    }

    static func cliOptedOut(_ environment: [String: String]) -> Bool {
        func on(_ key: String) -> Bool {
            guard let v = environment[key]?.lowercased() else { return false }
            return !v.isEmpty && v != "0" && v != "false"
        }
        return on("DO_NOT_TRACK") || on("HARBOFLY_NO_ANALYTICS")
    }

    /// Fora da produção, dá pra silenciar de vez:
    /// `defaults write app.harbofly.dev analyticsDisabledForTesting -bool YES`.
    private static var disabledForTesting: Bool {
        env != "prod" && UserDefaults.standard.bool(forKey: Prefs.analyticsDisabledForTesting)
    }

    // MARK: sessão de uso (popover/janela visível)

    /// Quando a interface ficou visível (nil = só barra de menus, nada na tela).
    private(set) static var uiOpenedAt: Date?

    /// Interface apareceu: nova sessão de uso.
    static func uiOpened() {
        guard enabled, uiOpenedAt == nil else { return }
        uiOpenedAt = Date()
        sessionID = String(Int(Date().timeIntervalSince1970))
        signal("ui_opened", background: false)
        heartbeat(human: true)
    }

    /// Interface sumiu: manda o tempo real de uso (engajamento de verdade).
    static func uiClosed() {
        guard enabled, let opened = uiOpenedAt else { return }
        let ms = max(0, Int(Date().timeIntervalSince(opened) * 1000))
        signal("ui_closed", metrics: ["seconds": (Double(ms) / 1000).rounded()],
               background: false, engagementMs: ms)
        uiOpenedAt = nil
    }

    /// Sessão dos eventos de fundo: uma por dia (início do dia, em segundos).
    private static func backgroundSessionID() -> String {
        String(Int(Date().timeIntervalSince1970) / 86_400 * 86_400)
    }

    /// Chamado no launch: sobe o envio.
    static func bootstrap() {
        guard enabled else { return }
        start()
    }

    private static func start() {
        guard !started else { return }
        started = true
        sessionID = String(Int(Date().timeIntervalSince1970))
        guard configured else { return }
        _ = clientID   // materializa/persiste o id anônimo
        userProps = collectUserProperties()

        // Aquisição: primeiro launch de todos, uma vez na vida do app.
        if !UserDefaults.standard.bool(forKey: Prefs.firstLaunchSent) {
            UserDefaults.standard.set(true, forKey: Prefs.firstLaunchSent)
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Prefs.firstLaunchTs)
            signal("app_first_launch")
        }
        signal("app_launched")
        startProductSignals()
    }

    // MARK: eventos
    //
    // Norte: cada sinal existe pra APRENDER e MELHORAR a ferramenta pro user.
    // Só nomes de evento, categorias genéricas de cache, nome de pasta de cache
    // não reconhecida (é do programa) e métricas numéricas — nunca caminho,
    // nome de projeto ou dado do usuário.

    /// Ativação: scan concluído. `recoverableBytes` = só o que o app apaga;
    /// `byCategory` = composição por tipo genérico (pra saber quais caches são
    /// mais comuns/pesados na base e priorizar o roadmap); `freeRatio` = pressão
    /// de disco (quanta dor a base sente).
    /// Scans de fundo (timer) só são enviados de 6 em 6 h: o app escaneia a cada
    /// 30 min e isso inflava "uso" (medido: ~245 scan_finished/usuário/mês).
    static let backgroundScanInterval: TimeInterval = 6 * 3600
    private static var lastBackgroundScanSent: Date?

    static func scanFinished(durationMs: Int, itemCount: Int, recoverableBytes: Int64,
                             freeRatio: Double, byCategory: [String: Int64],
                             growthBadges: Int = 0, growthAggregates: Int = 0, trigger: String = "other",
                             slowest: [(name: String, ms: Int)] = [], boundedTimeouts: Int = 0) {
        guard enabled else { return }
        if configured, !UserDefaults.standard.bool(forKey: Prefs.firstScanSent) {
            UserDefaults.standard.set(true, forKey: Prefs.firstScanSent)
            signal("scan_first", parameters: ["trigger": trigger], floatValue: gb(recoverableBytes))
        }
        let background = trigger == "timer" || trigger == "autoclean"
        if background {
            if let last = lastBackgroundScanSent, Date().timeIntervalSince(last) < backgroundScanInterval { return }
            lastBackgroundScanSent = Date()
        }
        var parameters = ["trigger": trigger]
        var metrics: [String: Double] = [
            "item_count": Double(itemCount), "duration_ms": Double(durationMs),
            "free_pct": (freeRatio * 100).rounded(),
            // Avisos de crescimento: selo no próprio item × linha de soma.
            "growth_badges": Double(growthBadges),
            "growth_aggregates": Double(growthAggregates),
            // Scanners com teto que estouraram (pasta travada no kernel).
            "bounded_timeouts": Double(boundedTimeouts)]
        // Onde o scan gastou: os 2 scanners mais lentos (id fixo, nunca caminho).
        for (i, s) in slowest.prefix(2).enumerated() {
            let key = i == 0 ? "slowest" : "slowest2"
            parameters[key] = s.name
            metrics[key + "_ms"] = Double(s.ms)
        }
        signal("scan_finished", parameters: parameters, metrics: metrics,
               floatValue: gb(recoverableBytes), background: background)
        // Composição (presença + peso de cada categoria): 1x por dia, não a cada
        // scan (medido: 143 mil eventos/mês, ruído que afogava o resto).
        guard dailyOnce("landscape") else { return }
        var merged: [String: Int64] = [:]
        for (category, bytes) in byCategory { merged[AnalyticsCategory.sanitize(category), default: 0] += bytes }
        for (category, bytes) in merged {
            signal("cache_present", parameters: ["category": category], floatValue: gb(bytes), background: background)
        }
    }

    /// true na 1ª chamada do dia (local) para a chave; false nas outras.
    static func dailyOnce(_ key: String, defaults d: UserDefaults = .standard, now: Date = Date()) -> Bool {
        let day = Int(now.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: now))) / 86_400
        let k = "hf.analytics.daily.\(key)"
        guard d.integer(forKey: k) != day else { return false }
        d.set(day, forKey: k)
        return true
    }

    // MARK: adoção de features (item 1) — 1x por sessão pra medir descoberta.
    private static var featuresSeen = Set<String>()
    static func featureUsed(_ name: String) {
        guard enabled, started, featuresSeen.insert(name).inserted else { return }
        signal("feature_used", parameters: ["name": name])
    }

    /// Loop viral: compartilhou o card de conquista ou o recap do histórico.
    static func shared(_ kind: String) {
        guard enabled else { return }
        signal("share_tapped", parameters: ["kind": kind])
    }

    /// Resumo do ano: convite mostrado/dispensado, aberto (de onde), cartão visto, compartilhado.
    private static var yearRecapPromptSent = false
    static func yearRecap(_ action: String, trigger: String? = nil) {
        guard enabled, started else { return }
        if action == "prompt_shown" {
            guard !yearRecapPromptSent else { return }
            yearRecapPromptSent = true
        }
        var p = ["action": action]
        if let trigger { p["trigger"] = trigger }
        signal("year_recap", parameters: p)
    }

    /// Aba "Em execução": quantos itens por tipo e memória somada. Só tipo e
    /// número — nunca nome de processo, projeto ou porta.
    static func devProcesses(_ action: String, items: [DevProcesses.Item]) {
        guard enabled, started else { return }
        let mem = items.reduce(Int64(0)) { $0 + $1.footprint }
        var metrics: [String: Double] = ["item_count": Double(items.count)]
        for k in DevProcesses.Kind.allCases {
            metrics["n_\(k.rawValue)"] = Double(items.filter { $0.kind == k }.count)
        }
        signal("dev_processes", parameters: ["action": action], metrics: metrics,
               floatValue: Double(mem) / 1e9)
    }
    /// Confirmação de encerrar: mostrada, cancelada (pra ver o que assusta).
    static func devProcessConfirm(_ action: String, kind: DevProcesses.Kind, force: Bool) {
        guard enabled, started else { return }
        signal("dev_process_confirm", parameters: ["action": action, "kind": kind.rawValue,
                                                   "mode": force ? "force" : "term"])
    }
    static func devProcessStopped(_ item: DevProcesses.Item, result: DevProcessProbe.StopResult, forced: Bool) {
        guard enabled, started else { return }
        signal("dev_process_stop", parameters: [
            "kind": item.kind.rawValue,
            "state": "\(result)",
            "mode": forced ? "force" : "term",
        ], floatValue: Double(item.footprint) / 1e9)
    }

    /// Conta opcional: só a ação (code_sent, signed_in, signed_out, deleted,
    /// marketing_opt_in/out, prompt_shown). Nunca e-mail nem id de usuário.
    static func account(_ action: String, metrics: [String: Double] = [:]) {
        guard enabled, started else { return }
        signal("account", parameters: ["action": action], metrics: metrics)
    }

    /// `from`: de onde a tela de mensagem foi aberta ("settings" | "after_clean"),
    /// para saber se a pergunta depois da limpeza traz mais gente.
    static func feedbackOpened(from: String) {
        guard enabled else { return }
        signal("feedback_opened", parameters: ["from": from])
    }
    static func feedbackSent(type: String) {
        guard enabled else { return }
        signal("feedback_sent", parameters: ["type": type])
    }

    // MARK: auto-clean (item 2)
    /// Usuário mudou a config do auto-clean (ligar/desligar, gatilho, escopo).
    static func autoCleanConfigured(enabled on: Bool, trigger: String, scope: String, worktrees: Bool) {
        guard enabled else { return }
        signal("autoclean_configured",
               parameters: ["enabled": on ? "true" : "false", "trigger": trigger, "scope": scope,
                            "worktrees": worktrees ? "true" : "false"])
    }
    /// O auto-clean disparou de verdade — quanto entregou e em que contexto.
    static func autoCleanRan(trigger: String, scope: String, freedBytes: Int64, itemCount: Int) {
        guard enabled else { return }
        signal("autoclean_ran",
               parameters: ["trigger": trigger, "scope": scope],
               metrics: ["item_count": Double(itemCount)],
               floatValue: gb(freedBytes))
    }

    // MARK: worktrees (1.16) — só contagens e GB; nunca repo, branch ou caminho.

    private static var worktreesSeenSent = false
    /// Paisagem de worktrees, 1x por sessão: o problema existe e em que escala?
    /// `agent` = criadas por agente (pasta `.claude/worktrees`), proxy do uso de
    /// agentes de código — a origem provável do acúmulo.
    static func worktreesSeen(total: Int, removable: Int, locked: Int, dirty: Int, detached: Int,
                              orphanRepos: Int, idle: Int, agent: Int,
                              bytes: Int64, removableBytes: Int64) {
        guard enabled, started, !worktreesSeenSent, total + orphanRepos > 0 else { return }
        worktreesSeenSent = true
        signal("worktrees_seen",
               metrics: ["total": Double(total), "removable": Double(removable), "locked": Double(locked),
                         "dirty": Double(dirty), "detached": Double(detached),
                         "orphan_repos": Double(orphanRepos), "idle": Double(idle), "agent": Double(agent),
                         "removable_gb": gb(removableBytes)],
               floatValue: gb(bytes))
    }

    /// Lembrete clicado nesta sessão: a próxima remoção manual conta como
    /// vinda do lembrete (fecha o funil enviado → aberto → removido).
    private static var reminderOpenedThisSession = false

    /// `action`: "sent" | "opened".
    static func worktreeReminder(_ action: String, count: Int = 0, idleDays: Int = 0, bytes: Int64 = 0) {
        if action == "opened" { reminderOpenedThisSession = true }
        guard enabled else { return }
        signal("worktree_reminder", parameters: ["action": action],
               metrics: ["count": Double(count), "idle_days": Double(idleDays)],
               floatValue: gb(bytes))
    }

    /// Resultado de uma remoção. `source`: "manual" | "auto" (vira "reminder"
    /// quando o lembrete foi aberto na sessão). Recusas do git por motivo
    /// genérico: travada, com mudanças ou outro — nunca o texto do git.
    static func worktreesRemoved(source: String, ok: Int, refusedLocked: Int, refusedDirty: Int,
                                 refusedOther: Int, pruned: Int, freedBytes: Int64) {
        guard enabled, ok + refusedLocked + refusedDirty + refusedOther + pruned > 0 else { return }
        let src = (source == "manual" && reminderOpenedThisSession) ? "reminder" : source
        signal("worktrees_removed", parameters: ["origin": src],
               metrics: ["ok": Double(ok), "refused_locked": Double(refusedLocked),
                         "refused_dirty": Double(refusedDirty), "refused_other": Double(refusedOther),
                         "pruned": Double(pruned)],
               floatValue: gb(freedBytes))
    }

    // MARK: runtimes de simulador (1.16)

    private static var runtimesSeenSent = false
    /// Espaço que fica FORA da pasta CoreSimulator, 1x por sessão (ao abrir o painel).
    static func simRuntimesSeen(count: Int, neverUsed: Int, deletable: Int, bytes: Int64, neverUsedBytes: Int64) {
        guard enabled, started, !runtimesSeenSent, count > 0 else { return }
        runtimesSeenSent = true
        signal("sim_runtimes_seen",
               metrics: ["count": Double(count), "never_used": Double(neverUsed),
                         "deletable": Double(deletable), "never_used_gb": gb(neverUsedBytes)],
               floatValue: gb(bytes))
    }

    static func runtimesDeleted(ok: Int, failed: Int, neverUsed: Int, freedBytes: Int64) {
        guard enabled else { return }
        signal("runtimes_deleted",
               metrics: ["ok": Double(ok), "failed": Double(failed), "never_used": Double(neverUsed)],
               floatValue: gb(freedBytes))
    }

    // MARK: personalização da lista (1.16)

    private static var uiPrefsSent = false
    /// Estado das preferências, 1x por sessão: mede a PREVALÊNCIA (quantos
    /// usam a lista personalizada), não só quem mexeu nesta sessão.
    static func uiPrefs(tierOrder: String, collapsed: String,
                        reminder: Bool, idleDays: Int, autoWorktrees: Bool) {
        guard enabled, started, !uiPrefsSent else { return }
        uiPrefsSent = true
        signal("ui_prefs",
               parameters: ["tier_order": tierOrder,
                            "collapsed": collapsed.isEmpty ? "none" : collapsed,
                            "wt_reminder": reminder ? "on" : "off",
                            "auto_worktrees": autoWorktrees ? "on" : "off"],
               metrics: ["idle_days": Double(idleDays)])
    }

    /// Uma mudança na lista. `kind`: "collapse" | "expand" | "reorder" | "sort" |
    /// "wt_reminder" | "idle_days". `method` só pro reorder: "drag" | "menu".
    /// Fim de uma medição do mapa: escopo, quanto levou, se a conta fechou e o
    /// que ficou de fora (por motivo e, nas pastas travadas, qual pasta padrão).
    static func mapMeasured(_ r: MapReport) {
        guard enabled else { return }
        signal("map_measured", parameters: r.parameters, metrics: r.metrics, floatValue: r.gb)
    }

    /// Uso do mapa: entrar numa pasta (profundidade), Finder, limpeza, medir de
    /// novo, trocar de escopo e abrir uma fatia de volume (qual).
    static func mapAction(_ action: String, scope: DiskMapPlan.Scope, type: String? = nil, depth: Int? = nil) {
        guard enabled else { return }
        var params = ["action": action, "scope": scope.rawValue]
        if let type { params["type"] = type }
        if let depth { params["mode"] = depth >= 3 ? "3plus" : String(depth) }
        signal("map_action", parameters: params)
    }

    /// Uso dos painéis laterais (Apps, Duplicatas, Em execução): ver o detalhe de
    /// um item e as ações que só existem ali (clone, abrir Discos).
    static func panelAction(_ pane: String, _ action: String) {
        guard enabled else { return }
        signal("panel_action", parameters: ["name": pane, "action": action])
    }

    static func uiChanged(kind: String, value: String, method: String? = nil) {
        guard enabled else { return }
        var params = ["kind": kind, "choice": value]
        if let method { params["method"] = method }
        signal("ui_changed", parameters: params)
    }

    // MARK: duplicatas (item 3)
    static func duplicatesScanned(groups: Int, reclaimableBytes: Int64, durationMs: Int) {
        guard enabled else { return }
        signal("duplicates_scanned",
               metrics: ["groups": Double(groups), "duration_ms": Double(durationMs)],
               floatValue: gb(reclaimableBytes))
    }
    /// `origin`: aba Duplicatas ou janela Discos (antes eram indistinguíveis).
    static func duplicatesDeleted(mode: String, freedBytes: Int64, count: Int, origin: String = "duplicates") {
        guard enabled else { return }
        signal("duplicates_deleted",
               parameters: ["mode": mode, "trigger": origin],
               metrics: ["count": Double(count)],
               floatValue: gb(freedBytes))
    }

    /// "Liberar sem apagar" (clone APFS): quantas cópias viraram clone, quantas
    /// ficaram de fora, GB estimado (soma dos tamanhos) e medido (statfs). A
    /// diferença entre os dois mostra quantas já eram clones.
    static func duplicatesCloned(count: Int, skipped: Int, failed: Int, estimatedBytes: Int64, measuredBytes: Int64) {
        guard enabled else { return }
        signal("duplicates_cloned",
               metrics: ["count": Double(count), "item_count": Double(skipped + failed),
                         "groups": gb(estimatedBytes)],
               floatValue: gb(measuredBytes))
    }

    // MARK: discos conectados
    /// Inventário de um volume. `fsType` é o tipo do filesystem ("exfat",
    /// "apfs"…) — genérico como a categoria do CleanTarget, nunca o nome do
    /// disco nem caminho.
    static func volumeIndexed(files: Int, bytes: Int64, fsType: String, durationMs: Int) {
        guard enabled else { return }
        signal("volume_indexed",
               parameters: ["fs": fsType],
               metrics: ["files": Double(files), "duration_ms": Double(durationMs)],
               floatValue: gb(bytes))
    }
    /// Comparação entre volumes: quantos grupos cruzam discos e quanto daria
    /// para liberar no volume escolhido.
    static func crossVolumeScanned(groups: Int, reclaimableBytes: Int64, durationMs: Int) {
        guard enabled else { return }
        signal("crossvolume_scanned",
               metrics: ["groups": Double(groups), "duration_ms": Double(durationMs)],
               floatValue: gb(reclaimableBytes))
    }

    /// Falhas (item 6): "delete" | "dockerPrune" | "feedback" | "duplicates".
    /// `reason` (opcional): rótulo genérico do motivo — ex.: "notFound" |
    /// "permission" | "busy" | "other" — nunca caminho/nome, só pra diagnosticar
    /// em campo mantendo a privacidade.
    /// Algo deu errado pro usuário. `category` = onde (delete, scan, uninstall,
    /// account, sync…); `reason` = motivo genérico; `kind` = categoria genérica
    /// do item; `count` = quantos itens falharam. Nunca caminho nem nome.
    static func failure(_ category: String, reason: String? = nil, kind: String? = nil, count: Int? = nil,
                        stage: String? = nil) {
        guard enabled else { return }
        var parameters = ["category": category]
        // Etapa em andamento quando falhou (ex.: scanner do scan no watchdog).
        if let stage, !stage.isEmpty { parameters["stage"] = String(stage.prefix(40)) }
        if let reason { parameters["reason"] = String(reason.prefix(100)) }
        // Categoria genérica do item que falhou (ex.: DerivedData), nunca caminho.
        if let kind { parameters["kind"] = AnalyticsCategory.sanitize(kind) }
        signal("failure", parameters: parameters,
               metrics: count.map { ["item_count": Double($0)] } ?? [:])
    }

    /// O app não fechou normalmente na última vez (travou, foi forçado a sair
    /// ou o Mac desligou sem fechar). Medido por uma marca gravada no launch e
    /// apagada ao sair. `previous` = versão que estava rodando.
    static func uncleanExit(previousVersion: String) {
        guard enabled else { return }
        signal("app_unclean_exit", parameters: ["state": previousVersion])
    }

    // MARK: TIER 1 — descoberta de features

    /// Composição do público: toolchains que o user TEM (mesmo sem limpar),
    /// pra saber se a base é iOS/web/Android/AI e priorizar o roadmap. 1x/sessão.
    private static var ecosystemsSent = false

    /// Application Support aberto por app: quantos itens e quantas possíveis
    /// sobras de app desinstalado (e GB). 1x por sessão.
    private static var appSupportSent = false
    static func appSupportBreakdown(items: Int, leftovers: Int, leftoverBytes: Int64) {
        guard enabled, started, !appSupportSent else { return }
        appSupportSent = true
        signal("appsupport_breakdown", metrics: ["count": Double(items), "item_count": Double(leftovers)],
               floatValue: gb(leftoverBytes))
    }

    /// Snapshots locais do Time Machine: quantos e idade do mais antigo (dias).
    /// Mede se vale tratar snapshot velho que o macOS não purga. 1x por sessão.
    private static var snapshotsSent = false
    static func localSnapshots(count: Int, oldest: Date?) {
        guard enabled, started, !snapshotsSent else { return }
        snapshotsSent = true
        var metrics: [String: Double] = ["count": Double(count)]
        if let oldest { metrics["seconds"] = Date().timeIntervalSince(oldest) }
        signal("tm_snapshots", metrics: metrics)
    }

    /// Faixa "liberar X GB com segurança": "shown" (1x por sessão) | "clicked".
    /// A conversão final vem do delete_confirmed que segue o clique.
    private static var quickCleanShown = false
    static func quickClean(_ action: String) {
        guard enabled, started else { return }
        if action == "shown" {
            guard !quickCleanShown else { return }
            quickCleanShown = true
        }
        signal("quick_clean_\(action)")
    }
    static func ecosystems(_ list: [String]) {
        guard enabled, started, !ecosystemsSent, !list.isEmpty else { return }
        ecosystemsSent = true
        // Cabe em 100 caracteres (limite do GA4: o excesso era cortado em silêncio).
        signal("app_ecosystems", parameters: ["list": String(list.sorted().joined(separator: ",").prefix(100))])
    }

    /// Caches grandes que o app NÃO reconhece — contagem + total agregado.
    static func cacheUnrecognized(count: Int, totalBytes: Int64) {
        guard enabled, count > 0 else { return }
        signal("cache_unrecognized", metrics: ["count": Double(count)], floatValue: gb(totalBytes))
    }

    /// Nome de cada cache grande não reconhecido (o nome da pasta em
    /// ~/Library/Caches, que é do programa, não do usuário), pra decidir quais
    /// passar a reconhecer. Decisão do Carlos em 2026-12-08, revendo a anterior
    /// de mandar só o agregado. 1x por execução, no máx. as 20 maiores.
    static let maxUnrecognizedNames = 20
    static func cacheUnrecognizedItems(_ items: [(name: String, bytes: Int64)]) {
        guard enabled else { return }
        for item in items.sorted(by: { $0.bytes > $1.bytes }).prefix(maxUnrecognizedNames) {
            signal("cache_unrecognized_item",
                   parameters: ["name": String(item.name.prefix(100))],
                   floatValue: gb(item.bytes))
        }
    }

    /// Hibernação de artefatos: hibernated | restored | failed | restore_failed.
    /// `bytes` = espaço liberado (original − zip) ou restaurado. Nunca o caminho.
    static func hibernation(_ action: String, bytes: Int64) {
        guard enabled else { return }
        signal("hibernation", parameters: ["action": action], floatValue: gb(max(0, bytes)))
    }

    /// Funil de decisão: categorias que o user SELECIONOU ao abrir o diálogo
    /// (cruzado com delete_confirmed dá o abandono por categoria).
    static func deleteSelected(byCategory: [String: Int64]) {
        guard enabled else { return }
        for (category, bytes) in byCategory {
            signal("delete_selected", parameters: ["category": AnalyticsCategory.sanitize(category)],
                   floatValue: gb(bytes))
        }
    }

    // MARK: TIER 2 — valor e retenção

    /// Funil da oferta proativa: "shown" | "accepted" | "snoozed".
    static func offer(_ action: String) {
        guard enabled else { return }
        signal("offer_\(action)")
    }

    /// Funil do card de apoio: "shown" | "pix_copied" | "link_opened" |
    /// "already" | "snoozed". `manual` = aberto pelo rodapé (não pós-limpeza).
    static func support(_ action: String, manual: Bool) {
        guard enabled else { return }
        signal("support_\(action)", parameters: ["source": manual ? "manual" : "post_clean"])
    }

    /// Estado do Docker no scan: "running" | "off" (engine desligado, valor
    /// perdido) | "absent". Alimenta um possível nudge "ligue o Docker".
    /// 1x por dia (era a cada scan, ~9,5 mil eventos/mês sem informação nova).
    static func dockerState(_ state: String) {
        guard enabled, started, dailyOnce("docker") else { return }
        signal("docker_state", parameters: ["state": state], background: uiOpenedAt == nil)
    }

    // MARK: TIER 3 — fricção e ações do tier informativo

    /// Ações no tier 🔵 informativo: "revealInFinder" | "deleteOldSims".
    static func infoAction(_ name: String) {
        guard enabled else { return }
        signal("info_action", parameters: ["action": name])
    }

    // MARK: capacidade — tempo em cada aba (cronometrado localmente)

    private static var currentPane: String?
    private static var paneStart: Date?
    /// Fecha a duração da aba anterior e abre a da nova. Emite `pane_duration`
    /// com o nome da aba que foi deixada e quantos segundos ficou nela.
    @MainActor
    static func paneSwitched(to name: String) {
        guard enabled, started else { return }
        let now = Date()
        if let prev = currentPane, let opened = paneStart {
            let seconds = Int(now.timeIntervalSince(opened).rounded())
            signal("pane_duration", parameters: ["name": prev], metrics: ["seconds": Double(seconds)])
        }
        currentPane = name
        paneStart = now
    }

    /// Conversão: usuário abriu o diálogo de exclusão.
    static func deleteClicked(mode: String, itemCount: Int) {
        guard enabled else { return }
        signal("delete_clicked",
               parameters: ["mode": mode],
               metrics: ["item_count": Double(itemCount)])
    }

    /// Conversão: exclusão concluída. `byCategory` = bytes liberados por tipo
    /// genérico de cache (nunca o caminho/nome de projeto real).
    /// Exclusão concluída. `trigger` = origem (manual, quick, auto…): o
    /// auto-clean entrava no funil manual (confirmados > cliques).
    static func deleteConfirmed(mode: String, freedBytes: Int64, itemCount: Int, byCategory: [String: Int64],
                                trigger: String = "manual") {
        guard enabled else { return }
        let background = trigger == "auto"
        signal("delete_confirmed",
               parameters: ["mode": mode, "trigger": trigger],
               metrics: ["item_count": Double(itemCount)],
               floatValue: gb(freedBytes), background: background)
        var merged: [String: Int64] = [:]
        for (category, bytes) in byCategory { merged[AnalyticsCategory.sanitize(category), default: 0] += bytes }
        for (category, bytes) in merged {
            signal("cache_cleaned", parameters: ["category": category, "trigger": trigger],
                   floatValue: gb(bytes), background: background)
        }
    }

    // MARK: helpers

    /// Metadados de device/locale como user_properties do GA4 — coletados só do
    /// próprio Mac (Locale, ProcessInfo, sysctl), nunca IP ou geolocalização.
    static func collectUserProperties() -> [String: [String: String]] {
        func p(_ v: String) -> [String: String] { ["value": v] }
        let appLang: String
        switch Lang.current {
        case .pt: appLang = "pt"
        case .en: appLang = "en"
        case .es: appLang = "es"
        case .fr: appLang = "fr"
        case .de: appLang = "de"
        case .zh: appLang = "zh"
        case .ko: appLang = "ko"
        }
        // Idioma foi escolhido na mão (Prefs.language setado) vs. seguindo o
        // sistema? Distingue "fallback pra en" de "escolha deliberada".
        let langManual = UserDefaults.standard.string(forKey: Prefs.language) != nil
        let os = ProcessInfo.processInfo.operatingSystemVersion
        // Dark mode sem AppKit: no macOS o modo escuro seta esse default global.
        let dark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        var props: [String: [String: String]] = [
            "lang": p(Locale.current.language.languageCode?.identifier ?? "und"),
            "app_lang": p(appLang),
            "lang_manual": p(langManual ? "1" : "0"),
            "region": p(Locale.current.region?.identifier ?? "ZZ"),
            "os_version": p("\(os.majorVersion).\(os.minorVersion)"),
            "appearance": p(dark ? "dark" : "light"),
            "app_version": p(AppInfo.version),
        ]
        if let model = macModel() { props["model"] = p(model) }
        // Sem Acesso Total ao Disco o macOS esconde pastas em silêncio (scan
        // incompleto). ~/Library/Safari só é listável com o acesso; negar não
        // mostra alerta nenhum.
        let fda = (try? FileManager.default.contentsOfDirectory(
            atPath: NSHomeDirectory() + "/Library/Safari")) != nil
        props["full_disk_access"] = p(fda ? "1" : "0")
        props["channel"] = p(env)
        // Forma dos ajustes (só liga/desliga e escolhas de lista): "que % usa X".
        let d = UserDefaults.standard
        func onOff(_ key: String, default def: Bool) -> String {
            (d.object(forKey: key) as? Bool ?? def) ? "1" : "0"
        }
        props["autoclean"] = p(onOff(Prefs.autoCleanEnabled, default: false))
        props["notify"] = p(onOff(Prefs.notifyEnabled, default: true))
        props["wt_reminder"] = p(onOff(Prefs.worktreeReminderEnabled, default: true))
        props["login_item"] = p(d.bool(forKey: Prefs.loginItemOn) ? "1" : "0")
        props["notif_perm"] = p(d.string(forKey: Prefs.notifPermission) ?? "unknown")
        props["account"] = p(SessionStore.hasSession ? "1" : "0")
        // Mesa e Documentos no iCloud: essas pastas passam pelo iCloud e podem
        // demorar no mapa e na limpeza. Só liga/desliga, pelo atributo do sistema.
        props["icloud_docs"] = p(MapReport.isICloudSynced(NSHomeDirectory() + "/Documents") ? "1" : "0")
        return props
    }

    /// Modelo do Mac (ex.: "Mac15,3") via sysctl — só o identificador de hardware,
    /// nunca serial nem nada que ligue a uma pessoa.
    static func macModel() -> String? {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    private static func gb(_ bytes: Int64) -> Double { Double(bytes) / 1_073_741_824 }

    /// Ponto único de saída: monta o payload do Measurement Protocol e faz um
    /// POST fire-and-forget (não bloqueia, falha em silêncio se estiver offline).
    /// `session_id` + `engagement_time_msec` são exigidos pelo GA4 pra o evento
    /// contar como engajamento e aparecer nos relatórios. `floatValue` (GB) vai
    /// como o param numérico `gb`.
    static func signal(_ name: String, parameters: [String: String] = [:],
                               metrics: [String: Double] = [:], floatValue: Double? = nil,
                               background: Bool? = nil, engagementMs: Int? = nil,
                               waitForDelivery: Bool = false) {
        guard started, configured, let url = endpoint, !disabledForTesting else { return }
        var params: [String: Any] = parameters
        // Metrics vão como número (GA4 só agrega custom metric com valor numérico).
        for (key, value) in metrics { params[key] = value }
        // Fundo = nada visível na tela (timer, auto-clean). Não conta como uso
        // humano: engagement 0 e sessão do dia, separada das sessões de uso.
        let bg = background ?? (uiOpenedAt == nil)
        params["bg"] = bg ? "1" : "0"
        params["env"] = env
        params["session_id"] = bg ? backgroundSessionID() : sessionID
        params["engagement_time_msec"] = engagementMs ?? (bg ? 0 : 100)
        if let floatValue { params["gb"] = floatValue }

        var body: [String: Any] = [
            "client_id": clientID,
            "non_personalized_ads": true,
            "events": [["name": name, "params": params]],
        ]
        if !userProps.isEmpty { body["user_properties"] = userProps }
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = data
        // O CLI sai logo depois: espera a entrega (até 2 s) senão o evento se perde.
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: req) { _, _, _ in done.signal() }.resume()
        if waitForDelivery { _ = done.wait(timeout: .now() + 2) }
    }
}

/// O que vai no evento `map_measured`, montado sem rede para dar para testar.
/// Só escolhas de lista e números: nenhum caminho, nome de pasta do usuário ou
/// nome de conta sai daqui (pasta fora da lista vira "other").
struct MapReport {
    let scope: DiskMapPlan.Scope
    let seconds: Double
    let tally: MapTally
    let root: MapNode
    let home: String
    /// first (sem mapa antes), manual ("Medir de novo") ou auto (mapa com mais de um dia).
    var trigger: String? = nil

    /// Pastas da home com nome padrão do macOS: dá para dizer qual travou.
    static let homeFolders: Set<String> = [
        "Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Public", "Applications", "Library",
    ]
    /// Pastas do volume de dados no disco inteiro.
    static let diskFolders: Set<String> = [
        "Applications", "Library", "private", "opt", "usr", "System", "Volumes", "cores", "sw", "Users",
    ]

    /// Nome que pode sair no analytics para a pasta de um trabalho.
    static func folderLabel(_ path: String, home: String) -> String {
        if path.hasPrefix(home + "/") {
            let first = String(path.dropFirst(home.count + 1).split(separator: "/").first ?? "")
            return homeFolders.contains(first) ? first : "other"
        }
        let parts = path.split(separator: "/").map(String.init)
        let data = DiskVolumes.dataRoot.split(separator: "/").map(String.init)
        let rel = parts.starts(with: data) ? Array(parts.dropFirst(data.count)) : parts
        guard let first = rel.first else { return "other" }
        if first == "Users" { return "other_account" }
        return diskFolders.contains(first) ? first : "other"
    }

    /// Pasta sincronizada pelo iCloud (Mesa e Documentos): tem o atributo do
    /// provedor de arquivos do sistema.
    static func isICloudSynced(_ path: String) -> Bool {
        getxattr(path, "com.apple.file-provider-domain-id", nil, 0, 0, XATTR_NOFOLLOW) > 0
    }

    var skipped: [MapNode] { root.skipped() }

    var parameters: [String: String] {
        var p: [String: String] = ["scope": scope.rawValue]
        if let trigger { p["trigger"] = trigger }
        let stalled = skipped.filter { $0.status == .skipped(.stalled) }
        p["state"] = tally.countCloses && !tally.interrupted && stalled.isEmpty ? "ok" : "incomplete"
        let reasons = Set(skipped.compactMap { n -> String? in
            if case .skipped(let why) = n.status { return why.rawValue }
            return nil
        })
        if !reasons.isEmpty { p["reason"] = reasons.sorted().joined(separator: ",") }
        let labels = Set(stalled.map { Self.folderLabel($0.path, home: home) })
        if !labels.isEmpty { p["list"] = labels.sorted().joined(separator: ",") }
        p["mode"] = seconds < 15 ? "lt15s" : seconds < 30 ? "lt30s" : seconds < 60 ? "lt60s"
            : seconds < 120 ? "lt120s" : "gte120s"
        return p
    }

    var gb: Double { Self.gb(root.bytes) }

    var metrics: [String: Double] {
        let unread = root.children.first { $0.kind == .unmeasured }?.bytes ?? 0
        return [
            "seconds": seconds.rounded(),
            "item_count": Double(tally.enumerated),
            "count": Double(tally.unreadable),
            "gb_unread": Self.gb(unread),
            "gb_clones": Self.gb(tally.cloneSharedBytes),
        ]
    }

    private static func gb(_ bytes: Int64) -> Double { (Double(bytes) / 1e8).rounded() / 10 }
}
