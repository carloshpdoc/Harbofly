import Foundation
import Darwin

/// Lê os processos do sistema (libproc + sysctl), as portas TCP em escuta (lsof)
/// e os simuladores ligados (simctl), e encerra o que o usuário escolher.
/// A decisão do que listar fica em `DevProcesses.classify` (lógica pura).
enum DevProcessProbe {

    /// pids vivos no sistema inteiro.
    /// pids vivos no sistema inteiro. Se o buffer encher (processos nascendo
    /// entre as duas chamadas), tenta de novo maior: lista truncada faria um
    /// líder vivo parecer morto e criaria um falso órfão. nil = não deu.
    static func allPIDs() -> [Int32]? {
        var extra = 256
        for _ in 0..<4 {
            let n = proc_listallpids(nil, 0)
            guard n > 0 else { return nil }
            var buf = [pid_t](repeating: 0, count: Int(n) + extra)
            let got = buf.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
            if got > 0 && Int(got) < buf.count { return Array(buf.prefix(Int(got))).filter { $0 > 0 } }
            extra *= 4
        }
        return nil
    }

    struct BSD { let ppid: Int32; let pgid: Int32; let uid: UInt32; let hasTTY: Bool; let startTs: Double }

    static func bsdInfo(_ pid: Int32) -> BSD? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        // e_tdev = dispositivo do terminal; sem terminal o kernel devolve NODEV
        // ((dev_t)-1 → UInt32.max). 0 é um dispositivo válido (/dev/console).
        let noTTY = info.e_tdev == UInt32.max
        return BSD(ppid: Int32(info.pbi_ppid), pgid: Int32(info.pbi_pgid), uid: info.pbi_uid,
                   hasTTY: !noTTY,
                   startTs: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1_000_000)
    }

    /// O processo ignora SIGHUP (nohup)? Lido do kinfo_proc.
    static func hupIgnored(_ pid: Int32) -> Bool {
        var kp = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &kp, &size, nil, 0) == 0, size > 0 else { return false }
        return kp.kp_proc.p_sigignore & (1 << (SIGHUP - 1)) != 0
    }

    static func path(_ pid: Int32) -> String {
        var buf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        return n > 0 ? String(cString: buf) : ""
    }

    static func footprint(_ pid: Int32) -> Int64 {
        var info = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return ok == 0 ? Int64(info.ri_phys_footprint) : 0
    }

    static func cwd(_ pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let s = withUnsafeBytes(of: info.pvi_cdir.vip_path) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        return s.isEmpty ? nil : s
    }

    /// argv via KERN_PROCARGS2: [argc][exec path\0…][argv0\0argv1\0…].
    static func args(_ pid: Int32) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0 else { return [] }
        let argc = buf.withUnsafeBytes { $0.load(as: Int32.self) }
        var i = MemoryLayout<Int32>.size
        while i < size && buf[i] != 0 { i += 1 }          // exec path
        while i < size && buf[i] == 0 { i += 1 }          // padding
        var out: [String] = []
        var start = i
        while i < size && out.count < argc {
            if buf[i] == 0 {
                out.append(String(decoding: buf[start..<i], as: UTF8.self))
                start = i + 1
            }
            i += 1
        }
        return out
    }

    /// pid → portas TCP em escuta, do usuário atual. lsof com teto de tempo: se
    /// travar, segue sem portas (a classificação não depende só delas).
    static func listeningPorts(uid: UInt32) -> [Int32: [Int]] {
        guard let out = run("/usr/sbin/lsof",
                            ["-b", "-S", "2", "-nP", "-iTCP", "-sTCP:LISTEN", "-a", "-u", "\(uid)", "-F", "pn"],
                            timeout: 5) else { return [:] }
        var result: [Int32: [Int]] = [:]
        var pid: Int32 = 0
        for line in out.split(separator: "\n") {
            if line.hasPrefix("p") { pid = Int32(line.dropFirst()) ?? 0 }
            else if line.hasPrefix("n"), pid > 0,
                    let port = line.split(separator: ":").last.flatMap({ Int($0) }) {
                if !(result[pid]?.contains(port) ?? false) { result[pid, default: []].append(port) }
            }
        }
        return result
    }

    /// Simuladores ligados (udid, nome).
    static func bootedSimulators() -> [(udid: String, name: String)] {
        guard let out = run("/usr/bin/xcrun", ["simctl", "list", "devices", "booted", "-j"], timeout: 10),
              let data = out.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let devices = json["devices"] as? [String: [[String: Any]]] else { return [] }
        return devices.values.flatMap { $0 }.compactMap { d in
            guard (d["state"] as? String) == "Booted", let u = d["udid"] as? String,
                  let n = d["name"] as? String else { return nil }
            return (u, n)
        }
    }

    /// Retrato completo dos processos do usuário + pids vivos do sistema.
    /// nil se a lista de pids não pôde ser lida inteira (aí não dá pra afirmar
    /// que ninguém é órfão).
    static func snapshot() -> (procs: [DevProcesses.Proc], alive: Set<Int32>)? {
        let uid = getuid()
        guard let pids = allPIDs() else { return nil }
        let ports = listeningPorts(uid: uid)
        var procs: [DevProcesses.Proc] = []
        for pid in pids {
            guard let b = bsdInfo(pid), b.uid == uid else { continue }
            procs.append(DevProcesses.Proc(pid: pid, ppid: b.ppid, pgid: b.pgid, uid: b.uid,
                                           hasTTY: b.hasTTY, startTs: b.startTs, path: path(pid),
                                           args: args(pid), cwd: cwd(pid), hupIgnored: hupIgnored(pid),
                                           footprint: footprint(pid),
                                           ports: ports[pid] ?? []))
        }
        return (procs, Set(pids))
    }

    // MARK: encerrar

    enum StopResult: Equatable {
        case stopped
        /// Recebeu SIGTERM e não saiu no prazo: pede confirmação pra forçar.
        case stillRunning
        /// O pid não é mais o mesmo processo (saiu sozinho ou foi reaproveitado).
        case gone
        case failed
    }

    /// O pid ainda é o mesmo processo do retrato? Compara dono e hora de início.
    static func sameProcess(pid: Int32, startTs: Double) -> Bool {
        guard pid > 1, let b = bsdInfo(pid), b.uid == getuid() else { return false }
        return abs(b.startTs - startTs) < 0.001
    }

    /// Prazo pra sair depois do SIGTERM.
    static let gracePeriod: TimeInterval = 3

    /// Descendentes vivos do mesmo usuário (pela tabela de ppid do momento).
    static func descendants(of pid: Int32) -> [Int32] {
        let uid = getuid()
        var family: [Int32: [Int32]] = [:]
        for p in allPIDs() ?? [] {
            if let b = bsdInfo(p), b.uid == uid { family[b.ppid, default: []].append(p) }
        }
        var out: [Int32] = [], stack = family[pid] ?? []
        while let x = stack.popLast() {
            out.append(x)
            stack.append(contentsOf: family[x] ?? [])
        }
        return out.filter { $0 > 1 && $0 != getpid() }
    }

    /// Encerra o processo de forma ordenada: SIGTERM só na raiz e espera ela
    /// desligar os filhos (um orquestrador fecha os workers na ordem certa);
    /// depois, SIGTERM no que sobrou dos descendentes. Com `force`, SIGKILL em
    /// todos. Reconfere a identidade da raiz antes de qualquer sinal.
    static func stop(pid: Int32, startTs: Double, force: Bool) -> StopResult {
        guard sameProcess(pid: pid, startTs: startTs) else { return .gone }
        // Identidade dos descendentes no momento do pedido (pid + início).
        let kids = descendants(of: pid).compactMap { p in bsdInfo(p).map { (p, $0.startTs) } }
        func alive(_ k: (Int32, Double)) -> Bool { sameProcess(pid: k.0, startTs: k.1) }

        if force {
            var sent = kill(pid, SIGKILL) == 0
            for k in kids where alive(k) { if kill(k.0, SIGKILL) == 0 { sent = true } }
            guard sent else { return .failed }
            return waitGone(pid: pid, startTs: startTs, seconds: 1) ? .stopped : .stillRunning
        }
        guard kill(pid, SIGTERM) == 0 else { return .failed }
        guard waitGone(pid: pid, startTs: startTs, seconds: gracePeriod) else { return .stillRunning }
        // Raiz saiu; quem ficou pra trás (filho que ignorou o fim do pai) recebe SIGTERM.
        let leftovers = kids.filter(alive)
        for k in leftovers { kill(k.0, SIGTERM) }
        if !leftovers.isEmpty { Thread.sleep(forTimeInterval: 1) }
        return .stopped
    }

    static func waitGone(pid: Int32, startTs: Double, seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if !sameProcess(pid: pid, startTs: startTs) { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return !sameProcess(pid: pid, startTs: startTs)
    }

    static func shutdownSimulator(_ udid: String) -> Bool {
        // Só UDIDs no formato do simctl (evita passar qualquer coisa adiante).
        guard UUID(uuidString: udid) != nil else { return false }
        return run("/usr/bin/xcrun", ["simctl", "shutdown", udid], timeout: 30) != nil
    }

    // MARK: subprocesso com teto de tempo

    /// Roda e devolve stdout; nil se falhar, sair com erro ou estourar o tempo.
    static func run(_ exe: String, _ args: [String], timeout: TimeInterval) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let done = DispatchSemaphore(value: 0)
        var data = Data()
        DispatchQueue.global().async {
            data = out.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            // SIGKILL (SIGTERM pode ser ignorado) e fecha a leitura: a thread de
            // leitura recebe EOF em vez de ficar presa pra sempre.
            kill(p.processIdentifier, SIGKILL)
            try? out.fileHandleForReading.close()
            return nil
        }
        p.waitUntilExit()
        return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}

/// Estado da aba "Em execução": escaneia em segundo plano e encerra sob pedido.
final class DevProcessesManager: ObservableObject {
    @Published var items: [DevProcesses.Item] = []
    @Published var scanning = false
    @Published var scannedOnce = false
    /// Itens que receberam SIGTERM e não saíram: a UI oferece forçar.
    @Published var stubborn: Set<String> = []
    @Published var stopping: Set<String> = []
    /// Itens cujo encerramento falhou (o sistema recusou o sinal ou o simctl).
    @Published var failed: Set<String> = []

    func scan() {
        guard !scanning else { return }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let sims = DevProcessProbe.bootedSimulators()
            // Sem a lista completa de pids, só os simuladores (nada de "órfão").
            let snap = DevProcessProbe.snapshot()
            if snap == nil { Analytics.failure("processes", reason: "pid_list") }
            let items = DevProcesses.classify(snap?.procs ?? [], uid: getuid(), selfPID: getpid(),
                                              now: Date().timeIntervalSince1970,
                                              simulators: sims, alivePIDs: snap?.alive)
            DispatchQueue.main.async {
                guard let self else { return }
                self.items = items
                self.stubborn = self.stubborn.intersection(items.map(\.id))
                self.scannedOnce = true
                self.scanning = false
                Analytics.devProcesses("listed", items: items)
            }
        }
    }

    func stop(_ item: DevProcesses.Item, force: Bool = false) {
        guard !stopping.contains(item.id) else { return }
        stopping.insert(item.id)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result: DevProcessProbe.StopResult
            if let udid = item.simulatorUDID {
                result = DevProcessProbe.shutdownSimulator(udid) ? .stopped : .failed
            } else {
                result = DevProcessProbe.stop(pid: item.pid, startTs: item.startTs, force: force)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.stopping.remove(item.id)
                self.failed.remove(item.id)
                Analytics.devProcessStopped(item, result: result, forced: force)
                switch result {
                case .stopped, .gone:
                    self.items.removeAll { $0.id == item.id }
                    self.stubborn.remove(item.id)
                case .stillRunning:
                    self.stubborn.insert(item.id)
                case .failed:
                    self.failed.insert(item.id)
                }
            }
        }
    }
}
