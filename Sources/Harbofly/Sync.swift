import Foundation

/// Limpezas dos OUTROS Macs da conta, baixadas pelo sync. Ficam separadas do
/// CleanLog local (que é a fonte da verdade deste Mac) e somem ao sair da conta.
enum RemoteLog {
    static func entries(defaults d: UserDefaults = .standard) -> [CleanLog.Entry] {
        CleanLog.parse(d.array(forKey: Prefs.remoteCleanHistory) as? [[String: Any]] ?? [])
    }

    static func replace(_ raw: [[String: Any]], defaults d: UserDefaults = .standard) {
        d.set(Array(raw.prefix(CleanLog.maxEntries * 2)), forKey: Prefs.remoteCleanHistory)
    }

    /// Ao sair: tira o histórico dos outros Macs e esquece o que já foi enviado
    /// (outra conta neste Mac recomeça do zero).
    static func clear(defaults d: UserDefaults = .standard) {
        d.removeObject(forKey: Prefs.remoteCleanHistory)
        d.removeObject(forKey: Prefs.syncSentIDs)
    }
}

/// Sync do histórico com a conta: sobe as limpezas deste Mac, baixa as dos
/// outros. Só os campos de `row(for:)`: nunca caminho, nome de pasta ou de
/// projeto, nem o nome do Mac (só o modelo de hardware).
@MainActor
enum SyncEngine {
    /// Identificador deste Mac na conta. Próprio, separado do client_id do
    /// analytics (o analytics anônimo não pode ser ligado à identidade).
    static var deviceID: String {
        let d = UserDefaults.standard
        if let id = d.string(forKey: Prefs.syncDeviceID) { return id }
        let id = UUID().uuidString.lowercased()
        d.set(id, forKey: Prefs.syncDeviceID)
        return id
    }

    static let uploadBatch = 200
    static let downloadLimit = 2000

    /// Linha enviada pra uma limpeza. Entradas antigas (antes da 1.18) podem ter
    /// nome de pasta do CLI em `cats`: sobem sem categorias.
    nonisolated static func row(for e: CleanLog.Entry, userID: String, deviceID: String) -> [String: Any] {
        let legacy = e.id.hasPrefix(CleanLog.legacyPrefix)
        return [
            "user_id": userID,
            "id": e.id,
            "device_id": deviceID,
            "ts": iso(e.ts),
            "bytes": e.bytes,
            "count": e.count,
            "src": legacy ? "legacy" : e.source.rawValue,
            "cats": legacy ? [String: Int64]() : e.cats,
        ]
    }

    /// Converte uma linha baixada para o formato do CleanLog (pra reaproveitar o parse).
    nonisolated static func localRaw(fromRow r: [String: Any]) -> [String: Any]? {
        guard let id = r["id"] as? String, let tsText = r["ts"] as? String,
              let ts = parseISO(tsText), let bytes = (r["bytes"] as? NSNumber)?.doubleValue else { return nil }
        let src = (r["src"] as? String).flatMap(CleanSource.init(rawValue:))?.rawValue ?? CleanSource.manual.rawValue
        let cats = (r["cats"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
        return ["id": id, "ts": ts, "bytes": bytes, "count": (r["count"] as? NSNumber)?.intValue ?? 0,
                "cats": cats, "src": src]
    }

    /// true se tudo deu certo.
    static func run(_ account: AccountManager) async -> Bool {
        guard let token = await account.validToken(), let userID = account.session?.userID else { return false }
        let device = deviceID
        do {
            try await AuthAPI.post("rest/v1/harbofly_devices",
                                   [["user_id": userID, "device_id": device,
                                     "model": Analytics.macModel() ?? "Mac",
                                     "app_version": AppInfo.version,
                                     "last_seen": iso(Date().timeIntervalSince1970)]],
                                   query: [URLQueryItem(name: "on_conflict", value: "user_id,device_id")],
                                   token: token, prefer: "resolution=merge-duplicates,return=minimal")

            let d = UserDefaults.standard
            var sent = Set(d.array(forKey: Prefs.syncSentIDs) as? [String] ?? [])
            let pending = CleanLog.entries().filter { !sent.contains($0.id) }
            for start in stride(from: 0, to: pending.count, by: uploadBatch) {
                let chunk = Array(pending[start..<min(start + uploadBatch, pending.count)])
                try await AuthAPI.post("rest/v1/harbofly_clean_events",
                                       chunk.map { row(for: $0, userID: userID, deviceID: device) },
                                       query: [URLQueryItem(name: "on_conflict", value: "user_id,id")],
                                       token: token, prefer: "resolution=merge-duplicates,return=minimal")
                chunk.forEach { sent.insert($0.id) }
                d.set(Array(sent), forKey: Prefs.syncSentIDs)
            }

            let rows = try await AuthAPI.request(
                "GET", "rest/v1/harbofly_clean_events",
                query: [URLQueryItem(name: "select", value: "id,ts,bytes,count,src,cats"),
                        URLQueryItem(name: "device_id", value: "neq.\(device)"),
                        URLQueryItem(name: "order", value: "ts.desc"),
                        URLQueryItem(name: "limit", value: "\(downloadLimit)")],
                token: token) as? [[String: Any]] ?? []
            // Sem avisar CleanLog.didChange: isso dispararia outro sync. A UI
            // re-renderiza pelo `lastSync` do AccountManager.
            let remote = rows.compactMap(localRaw(fromRow:))
            RemoteLog.replace(remote)
            Analytics.account("synced", metrics: ["uploaded": Double(pending.count),
                                                   "downloaded": Double(remote.count),
                                                   "dropped": Double(rows.count - remote.count)])
            return true
        } catch {
            let reason = (error as? AuthAPI.Failure).map(AccountManager.reason) ?? "unknown"
            Analytics.failure("sync", reason: reason)
            return false
        }
    }

    static func saveProfile(_ account: AccountManager, marketing: Bool) async {
        guard let token = await account.validToken(), let userID = account.session?.userID else { return }
        var row: [String: Any] = ["user_id": userID, "marketing_opt_in": marketing]
        row["marketing_opt_in_at"] = marketing ? iso(Date().timeIntervalSince1970) : NSNull()
        _ = try? await AuthAPI.post("rest/v1/harbofly_profiles", [row],
                                    query: [URLQueryItem(name: "on_conflict", value: "user_id")],
                                    token: token, prefer: "resolution=merge-duplicates,return=minimal")
    }

    /// Tudo que a conta guarda, pra "Exportar meus dados" (JSON legível).
    static func export(_ account: AccountManager) async -> Data? {
        guard let token = await account.validToken() else { return nil }
        func get(_ table: String) async -> Any {
            (try? await AuthAPI.request("GET", "rest/v1/\(table)",
                                        query: [URLQueryItem(name: "select", value: "*")], token: token)) ?? []
        }
        let all: [String: Any] = [
            "email": account.session?.email ?? "",
            "exported_at": iso(Date().timeIntervalSince1970),
            "profile": await get("harbofly_profiles"),
            "devices": await get("harbofly_devices"),
            "clean_events": await get("harbofly_clean_events"),
        ]
        return try? JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys])
    }

    nonisolated static func iso(_ ts: Double) -> String {
        ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: ts))
    }

    nonisolated static func parseISO(_ s: String) -> Double? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d.timeIntervalSince1970 }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)?.timeIntervalSince1970
    }
}
