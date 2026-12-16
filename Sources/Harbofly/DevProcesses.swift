import Foundation

/// "Sobras de dev em execução": decide, a partir de um retrato dos processos do
/// usuário, o que pode ser oferecido para encerrar e com que nível de cuidado.
/// Lógica pura (sem tocar em processo nenhum), pra ser testável: errar aqui
/// derruba o terminal ou o editor de alguém.
///
/// Regras medidas num Mac real (dez/2026): 548 processos com pai = launchd, dos
/// quais 201 eram shells de abas abertas. "Pai = 1" sozinho NÃO é órfão. Órfão
/// de verdade = pai morto, grupo de processos sem líder e sem terminal. Mas um
/// daemon de fork duplo (rails -d, gunicorn -D) ou um `nohup … &` tem a mesma
/// assinatura, e nem o session id separa os casos (medido: o `yarn dev` órfão
/// real tem sid == pgid). Por isso só é 🟢 o órfão sem porta aberta e sem
/// nohup; com porta ou nohup, alguém pode estar usando → 🟡 com confirmação.
enum DevProcesses {

    /// Retrato de um processo (preenchido pelo probe do sistema).
    struct Proc: Equatable {
        let pid: Int32
        let ppid: Int32
        let pgid: Int32
        let uid: UInt32
        let hasTTY: Bool
        /// Início do processo (segundos desde 1970): junto com o pid, identifica
        /// o processo sem confundir com outro que reaproveitou o mesmo pid.
        let startTs: Double
        /// Caminho do executável (pode ser vazio quando o sistema nega).
        let path: String
        let args: [String]
        let cwd: String?
        /// SIGHUP ignorado (nohup): foi desanexado de propósito.
        var hupIgnored: Bool = false
        /// Memória real (phys_footprint, a coluna "Memória" do Monitor de Atividade).
        let footprint: Int64
        let ports: [Int]

        var exe: String { (path as NSString).lastPathComponent }
        var commandLine: String { args.joined(separator: " ") }
    }

    enum Kind: String, CaseIterable {
        /// Dev server cujo terminal já fechou (yarn dev, vite, uvicorn…).
        case orphanServer
        /// Servidor MCP / auxiliar de agente cujo agente já morreu.
        case orphanAgentHelper
        /// Sessão de agente de IA de terminal aberta há muito tempo.
        case agentSession
        /// Daemon de build ocioso (Gradle, Kotlin).
        case buildDaemon
        /// Simulador iOS ligado.
        case simulator
    }

    enum Tier: Int, Comparable {
        /// Ninguém mais controla o processo; encerrar não perde trabalho.
        case safe
        /// Pode estar em uso; o usuário decide olhando o detalhe.
        case caution
        static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue }
    }

    /// Processos da árvore com o mesmo nome curto (o próprio processo fora).
    struct Member: Equatable, Identifiable {
        let title: String
        let count: Int
        let footprint: Int64
        var id: String { title }
    }

    struct Item: Equatable, Identifiable {
        let kind: Kind
        let tier: Tier
        let pid: Int32
        let startTs: Double
        /// Nome curto pra exibir ("yarn dev", "claude 2.1.325", "GradleDaemon").
        let title: String
        /// Projeto (nome da pasta raiz) — só exibido localmente, nunca enviado.
        let project: String?
        let ports: [Int]
        /// Memória somando os descendentes (uma sessão de agente arrasta seus MCPs).
        let footprint: Int64
        let ageSeconds: Double
        /// Simulador: UDID pro `simctl shutdown`.
        let simulatorUDID: String?
        /// Descendentes que saem junto (títulos, sem os MCP), pra confirmação.
        var children: [String] = []
        /// Memória só do processo, e quantos processos entram em `footprint`
        /// (ele + descendentes). Sem isso, 2,5 GB ao lado de "claude" pareciam do
        /// claude; medido em 2026-12-16: 203 MB dele + 29 filhos (servidores MCP).
        var ownFootprint: Int64 = 0
        var processCount = 1
        /// Os descendentes agrupados por nome, do que mais usa memória ao que
        /// menos, para a linha expandir e dizer o que são os "29 filhos".
        var members: [Member] = []
        var id: String { simulatorUDID ?? "\(pid)-\(Int64(startTs))" }
    }

    // MARK: padrões

    /// Executáveis de runtime de dev que hospedam dev servers.
    static let devRuntimes: Set<String> = [
        "node", "bun", "deno", "python", "python3", "Python", "ruby", "php", "uv", "uvicorn",
        "gunicorn", "java", "air", "dotnet",
    ]
    /// Palavras (inteiras) da linha de comando típicas de dev server / watcher.
    /// Comparação por palavra: "serve" não casa com "observer" nem "vite" com "invite".
    static let serverMarkers: Set<String> = [
        "dev", "vite", "next", "nuxt", "astro", "webpack", "nodemon", "serve", "uvicorn",
        "gunicorn", "runserver", "jekyll", "storybook", "metro", "watch", "--watch",
    ]
    /// Pedaços que denunciam servidor MCP / auxiliar de agente.
    static let agentHelperMarkers = ["mcp", "modelcontextprotocol"]
    /// Daemons de build (linha de comando).
    static let buildDaemonMarkers = [
        "org.gradle.launcher.daemon.bootstrap.GradleDaemon": "GradleDaemon",
        "org.jetbrains.kotlin.daemon.KotlinCompileDaemon": "KotlinCompileDaemon",
    ]
    /// Agentes de terminal: como reconhecer pelo caminho do executável.
    static let agentPathMarkers = [
        "/.local/share/claude/versions/": "claude",
        "/.local/bin/claude": "claude",
        "/.cursor/agent/": "cursor-agent",
        "/cursor-agent/versions/": "cursor-agent",
    ]
    /// Sessão de agente só entra na lista depois de aberta há este tempo.
    static let agentSessionMinAge = 86_400.0
    /// Daemon de build só entra depois de vivo há este tempo.
    static let buildDaemonMinAge = 1_800.0

    // MARK: classificação

    /// Classifica o retrato. `uid` é o do usuário atual; `selfPID` nunca entra.
    /// `simulators` = (udid, nome) dos simuladores ligados. `alivePIDs` = todos
    /// os pids vivos do sistema (inclusive de outros usuários, cujo retrato o
    /// probe nem sempre consegue ler); sem ele, usa os pids do retrato.
    static func classify(_ procs: [Proc], uid: UInt32, selfPID: Int32, now: Double,
                         simulators: [(udid: String, name: String)] = [],
                         alivePIDs: Set<Int32>? = nil) -> [Item] {
        let alive = alivePIDs ?? Set(procs.map(\.pid))
        var children: [Int32: [Proc]] = [:]
        for p in procs { children[p.ppid, default: []].append(p) }

        func treeStats(_ p: Proc) -> (footprint: Int64, count: Int) {
            var total: Int64 = 0, count = 0, stack = [p], seen = Set<Int32>()
            while let x = stack.popLast() {
                guard seen.insert(x.pid).inserted else { continue }
                total += max(0, x.footprint)
                count += 1
                stack.append(contentsOf: children[x.pid] ?? [])
            }
            return (total, count)
        }

        func descendants(_ p: Proc) -> [Proc] {
            var out: [Proc] = [], stack = children[p.pid] ?? [], seen = Set<Int32>()
            while let x = stack.popLast() {
                guard seen.insert(x.pid).inserted else { continue }
                out.append(x)
                stack.append(contentsOf: children[x.pid] ?? [])
            }
            return out
        }
        func members(_ p: Proc) -> [Member] {
            var groups: [String: (count: Int, footprint: Int64)] = [:]
            for d in descendants(p) {
                let t = shortTitle(d).trimmingCharacters(in: .whitespaces)
                groups[t, default: (0, 0)].count += 1
                groups[t, default: (0, 0)].footprint += max(0, d.footprint)
            }
            return groups.map { Member(title: $0.key, count: $0.value.count, footprint: $0.value.footprint) }
                .sorted { ($0.footprint, $1.title) > ($1.footprint, $0.title) }
        }
        func childTitles(_ p: Proc) -> [String] {
            descendants(p).filter { !isAgentHelper($0) }.map(shortTitle).reduce(into: [String]()) {
                if !$0.contains($1) && $0.count < 6 { $0.append($1) }
            }
        }

        var out: [Item] = []
        for p in procs where p.uid == uid && p.pid != selfPID && p.pid > 1 {
            let age = max(0, now - p.startTs)
            let tree = treeStats(p)
            let own = max(0, p.footprint)
            // Daemon de build primeiro: órfão ou não, pode estar no meio de um build.
            if let daemon = buildDaemonName(p) {
                guard age >= buildDaemonMinAge else { continue }
                out.append(Item(kind: .buildDaemon, tier: .caution, pid: p.pid, startTs: p.startTs,
                                title: daemon, project: nil, ports: p.ports, footprint: tree.footprint,
                                ageSeconds: age, simulatorUDID: nil, children: childTitles(p),
                                ownFootprint: own, processCount: tree.count, members: members(p)))
            } else if let kind = orphanKind(p, alive: alive) {
                let treeProcs = [p] + descendants(p)
                let ports = Array(Set(treeProcs.flatMap(\.ports))).sorted()
                // Porta aberta = alguém pode estar usando no navegador; nohup = foi de propósito.
                let tier: Tier = ports.isEmpty && !treeProcs.contains(where: \.hupIgnored) ? .safe : .caution
                out.append(Item(kind: kind, tier: tier, pid: p.pid, startTs: p.startTs,
                                title: shortTitle(p), project: projectName(p.cwd), ports: ports,
                                footprint: tree.footprint, ageSeconds: age, simulatorUDID: nil,
                                children: childTitles(p), ownFootprint: own, processCount: tree.count, members: members(p)))
            } else if let agent = agentName(p), p.ppid != 1 || p.hasTTY, age >= agentSessionMinAge,
                      !isAgentChild(p, procs: procs) {
                let version = versionFromPath(p.path).map { " \($0)" } ?? ""
                out.append(Item(kind: .agentSession, tier: .caution, pid: p.pid, startTs: p.startTs,
                                title: agent + version, project: projectName(p.cwd), ports: [],
                                footprint: tree.footprint, ageSeconds: age, simulatorUDID: nil,
                                children: childTitles(p), ownFootprint: own, processCount: tree.count, members: members(p)))
            }
        }
        for s in simulators {
            out.append(Item(kind: .simulator, tier: .caution, pid: 0, startTs: 0, title: s.name,
                            project: nil, ports: [], footprint: 0, ageSeconds: 0, simulatorUDID: s.udid))
        }
        return out.sorted { ($0.tier, -$0.footprint) < ($1.tier, -$1.footprint) }
    }

    /// Órfão de verdade e de dev: pai morto (adotado pelo launchd), grupo de
    /// processos sem líder vivo, sem terminal e com cara de dev server ou MCP.
    /// O nível (🟢/🟡) é decidido em `classify`, olhando portas e nohup.
    static func orphanKind(_ p: Proc, alive: Set<Int32>) -> Kind? {
        guard p.ppid == 1, !p.hasTTY, p.pgid != p.pid, !alive.contains(p.pgid) else { return nil }
        if isAgentHelper(p) { return .orphanAgentHelper }
        guard isDevRuntime(p.exe) else { return nil }
        if !p.ports.isEmpty || !serverMarkers.isDisjoint(with: words(p.commandLine)) { return .orphanServer }
        return nil
    }

    static func isAgentHelper(_ p: Proc) -> Bool {
        let cmd = p.commandLine.lowercased()
        return agentHelperMarkers.contains { cmd.contains($0) }
    }

    /// Runtime de dev pelo nome exato do executável (python3.12 conta como python).
    static func isDevRuntime(_ exe: String) -> Bool {
        devRuntimes.contains(exe) || exe.hasPrefix("python")
    }

    /// Palavras da linha de comando: nomes de arquivo sem o caminho, separadas por
    /// espaço, ":" e "=" ("vite.config" não vira "vite", mas "…/bin/vite" vira).
    static func words(_ cmd: String) -> Set<String> {
        Set(cmd.lowercased().split(whereSeparator: { " :=\t".contains($0) })
            .map { ($0 as Substring).split(separator: "/").last.map(String.init) ?? "" })
    }

    static func agentName(_ p: Proc) -> String? {
        agentPathMarkers.first { p.path.contains($0.key) }?.value
    }

    /// Um subprocesso de agente (ex.: o agente que roda outro agente) não conta
    /// como sessão própria: a sessão é a raiz.
    static func isAgentChild(_ p: Proc, procs: [Proc]) -> Bool {
        guard let parent = procs.first(where: { $0.pid == p.ppid }) else { return false }
        return agentName(parent) != nil
    }

    static func buildDaemonName(_ p: Proc) -> String? {
        let cmd = p.commandLine
        return buildDaemonMarkers.first { cmd.contains($0.key) }?.value
    }

    /// "…/claude/versions/2.1.325" → "2.1.325".
    static func versionFromPath(_ path: String) -> String? {
        let last = (path as NSString).lastPathComponent
        return DevVersions.numeric(last).count >= 2 ? last : nil
    }

    /// Ferramentas que dão nome ao processo quando aparecem na linha de comando.
    static let titleTools: Set<String> = [
        "yarn", "npm", "pnpm", "bun", "npx", "vite", "next", "nuxt", "astro", "webpack", "nodemon",
        "uvicorn", "gunicorn", "flask", "rails", "jekyll", "hugo", "storybook", "expo", "tsc",
    ]

    /// Título curto: a ferramenta e o argumento seguinte ("yarn dev",
    /// "uvicorn app:app"); sem ferramenta conhecida, o executável e os 1ºs argumentos.
    static func shortTitle(_ p: Proc) -> String {
        let args = p.args.map { ($0 as NSString).lastPathComponent }
        if let i = args.firstIndex(where: { titleTools.contains($0) }) {
            let rest = args[(i + 1)...].first { !$0.hasPrefix("-") }
            return ([args[i]] + (rest.map { [$0] } ?? [])).joined(separator: " ")
        }
        // Pula o interpretador ("python manage.py runserver" → "manage.py runserver").
        let useful = args.drop { isDevRuntime($0) }
        let words = (useful.isEmpty ? args[...] : useful).prefix(3).filter { !$0.hasPrefix("-") }
        let title = words.joined(separator: " ")
        return title.isEmpty ? p.exe : title
    }

    /// Marcadores de raiz de projeto, do mais forte ao mais fraco.
    static let projectMarkers = [".git", "package.json", "pyproject.toml", "Cargo.toml", "go.mod",
                                 "Package.swift", "Gemfile", "build.gradle", "build.gradle.kts"]

    /// Nome do projeto a partir da pasta de trabalho do processo: sobe até achar
    /// um marcador de raiz; sem marcador, usa a própria pasta. Home e / não contam.
    static func projectName(_ cwd: String?, exists: (String) -> Bool = {
        FileManager.default.fileExists(atPath: $0)
    }) -> String? {
        guard var dir = cwd, !dir.isEmpty else { return nil }
        let home = NSHomeDirectory()
        let start = dir
        while dir != "/" && dir != home && !dir.isEmpty {
            if projectMarkers.contains(where: { exists((dir as NSString).appendingPathComponent($0)) }) {
                return (dir as NSString).lastPathComponent
            }
            dir = (dir as NSString).deletingLastPathComponent
        }
        return (start == home || start == "/") ? nil : (start as NSString).lastPathComponent
    }
}
