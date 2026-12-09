import Foundation
import MetricKit
import Sparkle

/// Saúde técnica via MetricKit: travamentos (crash) e congelamentos (hang),
/// em todas as versões (MXDiagnosticPayload, macOS 12+). O Organizer do Xcode
/// não cobre app Developer ID, então sem isto não vemos crash nenhum.
/// Métricas diárias de consumo só no macOS 27+, pela API nova (`DailyMetrics`).
///
/// Nada de stack completo: só o tipo da exceção/sinal e uma assinatura curta
/// (hash dos 3 primeiros frames do próprio app) pra agrupar o mesmo crash.
final class HealthMonitor: NSObject, MXMetricManagerSubscriber {
    static let shared = HealthMonitor()

    func start() {
        MXMetricManager.shared.add(self)
        #if compiler(>=6.4)
        if #available(macOS 27, *) { DailyMetrics.start() }
        #endif
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for p in payloads {
            for c in p.crashDiagnostics ?? [] {
                let sig = Self.signature(c.callStackTree.jsonRepresentation())
                let report = [
                    "kind": c.exceptionType.map { "exc_\($0)" } ?? c.signal.map { "sig_\($0)" } ?? "unknown",
                    "state": c.metaData.applicationBuildVersion,
                    "name": sig,
                ]
                DispatchQueue.main.async { Analytics.health("app_crash", report) }
            }
            for h in p.hangDiagnostics ?? [] {
                let seconds = h.hangDuration.converted(to: .seconds).value
                let report = [
                    "kind": Self.hangBucket(seconds),
                    "state": h.metaData.applicationBuildVersion,
                    "name": Self.signature(h.callStackTree.jsonRepresentation()),
                ]
                DispatchQueue.main.async { Analytics.health("app_hang", report) }
            }
        }
    }

    /// Assinatura de 8 hex: hash dos 3 primeiros frames do próprio binário
    /// (nome + offset). Mesmo crash na mesma versão → mesma assinatura.
    static func signature(_ json: Data, binary: String = ProcessInfo.processInfo.processName) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let stacks = root["callStacks"] as? [[String: Any]] else { return "none" }
        let thread = stacks.first { ($0["threadAttributed"] as? Bool) == true } ?? stacks.first
        var frames: [String] = []
        var level = thread?["callStackRootFrames"] as? [[String: Any]] ?? []
        while let f = level.first, frames.count < 3 {
            if (f["binaryName"] as? String) == binary {
                frames.append("\(binary)+\((f["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue ?? 0)")
            }
            level = f["subFrames"] as? [[String: Any]] ?? []
        }
        guard !frames.isEmpty else { return "system" }
        // FNV-1a: estável entre execuções (o Hasher do Swift muda a cada launch).
        var h: UInt32 = 2_166_136_261
        for byte in frames.joined(separator: "|").utf8 { h = (h ^ UInt32(byte)) &* 16_777_619 }
        return String(format: "%08x", h)
    }

    static func hangBucket(_ seconds: Double) -> String {
        switch seconds {
        case ..<2: return "lt2s"
        case ..<5: return "lt5s"
        case ..<10: return "lt10s"
        default: return "gte10s"
        }
    }
}

#if compiler(>=6.4)
/// Consumo diário do app pela API nova do MetricKit (macOS 27+): tempo de CPU,
/// escrita em disco e congelamentos. Pico de memória não existe no macOS nessa
/// API (só no iOS). A API antiga (MXMetricPayload) é obsoleta e indisponível no
/// macOS em SDKs anteriores.
@available(macOS 27, *)
enum DailyMetrics {
    /// Mantido vivo enquanto o app roda: os relatórios chegam por ele.
    static let manager = MetricManager()

    static func start() {
        Task.detached(priority: .utility) {
            for await report in manager.metricReports {
                let m = summarize(report)
                let version = report.environment?.latestApplicationVersion ?? AppInfo.version
                await MainActor.run { Analytics.healthMetrics(version: version, metrics: m) }
            }
        }
    }

    /// Soma os valores do relatório. Usa os intervalos (cada um com seus
    /// valores); se o relatório só tiver entradas por estado, usa essas.
    static func summarize(_ report: MetricReport) -> [String: Double] {
        let values = report.intervalEntries.isEmpty
            ? report.stateEntries.flatMap(\.values)
            : report.intervalEntries.flatMap(\.values)
        var cpu = 0.0, writesMB = 0.0, hangs = 0
        var sawCPU = false, sawWrites = false, sawHangs = false
        for v in values {
            switch v {
            case .cpuTime(let c):
                cpu += c.value.converted(to: .seconds).value; sawCPU = true
            case .logicalDiskWrites(let w):
                writesMB += w.value.converted(to: .megabytes).value; sawWrites = true
            case .hangTime(let h):
                hangs += h.histogram.buckets.reduce(0) { $0 + $1.count }; sawHangs = true
            default:
                continue
            }
        }
        var out: [String: Double] = [:]
        if sawCPU { out["cpu_s"] = cpu.rounded() }
        if sawWrites { out["writes_mb"] = writesMB.rounded() }
        if sawHangs { out["hangs"] = Double(hangs) }
        return out
    }
}
#endif

/// Funil de atualização do Sparkle: achou, a pessoa instalou/pulou/dispensou,
/// falhou no download ou no ciclo.
final class UpdateAnalytics: NSObject, SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        DispatchQueue.main.async { Analytics.update("found", version: item.displayVersionString) }
    }

    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
                 forUpdate updateItem: SUAppcastItem, state: SPUUserUpdateState) {
        let action: String
        switch choice {
        case .install: action = "install"
        case .dismiss: action = "dismiss"
        case .skip: action = "skip"
        @unknown default: action = "other"
        }
        DispatchQueue.main.async { Analytics.update(action, version: updateItem.displayVersionString) }
    }

    func updater(_ updater: SPUUpdater, failedToDownloadUpdate item: SUAppcastItem, error: Error) {
        let code = (error as NSError).code
        DispatchQueue.main.async { Analytics.update("download_failed", version: item.displayVersionString, code: code) }
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        let e = error as NSError
        // "Sem atualização" também chega aqui como erro: não é falha.
        guard e.code != Int(SUError.noUpdateError.rawValue) else { return }
        DispatchQueue.main.async { Analytics.update("aborted", version: nil, code: e.code) }
    }

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        DispatchQueue.main.async { Analytics.update("installing", version: item.displayVersionString) }
    }
}
