import Foundation
import Security

/// Conta OPCIONAL: e-mail + código de 6 dígitos (Supabase Auth, API REST).
/// Nada no app depende dela; ela só sincroniza o histórico entre Macs.
///
/// Sem Sign in with Apple: a Apple não libera esse entitlement para app
/// distribuído fora da App Store (Developer ID). Sem link mágico: scanners de
/// e-mail abrem o link e queimam o token antes da pessoa clicar.
struct AccountSession: Codable, Equatable {
    var accessToken: String
    var refreshToken: String
    /// Expiração do access token (segundos desde 1970).
    var expiresAt: Double
    var userID: String
    var email: String
}

/// Chamadas à API de Auth. Funções puras sobre URLSession, sem estado.
enum AuthAPI {
    enum Failure: Error, Equatable {
        case invalidEmail, invalidCode, rateLimited, network, server(Int)
    }

    static func sendCode(email: String) async throws {
        _ = try await post("auth/v1/otp", ["email": email, "create_user": true])
    }

    static func verify(email: String, code: String) async throws -> AccountSession {
        let json = try await post("auth/v1/verify", ["type": "email", "email": email, "token": code])
        guard let s = session(from: json, fallbackEmail: email) else { throw Failure.invalidCode }
        return s
    }

    static func refresh(_ s: AccountSession) async throws -> AccountSession {
        let json = try await post("auth/v1/token", ["refresh_token": s.refreshToken],
                                  query: [URLQueryItem(name: "grant_type", value: "refresh_token")])
        guard let new = session(from: json, fallbackEmail: s.email) else { throw Failure.server(0) }
        return new
    }

    static func signOut(_ s: AccountSession) async {
        _ = try? await post("auth/v1/logout", [:], token: s.accessToken)
    }

    /// Monta a sessão a partir da resposta do Auth (verify e refresh têm o mesmo formato).
    static func session(from json: Any?, fallbackEmail: String,
                        now: Double = Date().timeIntervalSince1970) -> AccountSession? {
        guard let d = json as? [String: Any],
              let access = d["access_token"] as? String, let refresh = d["refresh_token"] as? String,
              let user = d["user"] as? [String: Any], let id = user["id"] as? String else { return nil }
        let expiresIn = (d["expires_in"] as? Double) ?? Double(d["expires_in"] as? Int ?? 3600)
        return AccountSession(accessToken: access, refreshToken: refresh, expiresAt: now + expiresIn,
                              userID: id, email: (user["email"] as? String) ?? fallbackEmail)
    }

    /// POST JSON na API do projeto. `token` = sessão do usuário (senão, só a key pública).
    @discardableResult
    static func post(_ path: String, _ body: Any, query: [URLQueryItem] = [], token: String? = nil,
                     prefer: String? = nil) async throws -> Any? {
        try await request("POST", path, body: body, query: query, token: token, prefer: prefer)
    }

    static func request(_ method: String, _ path: String, body: Any? = nil, query: [URLQueryItem] = [],
                        token: String? = nil, prefer: String? = nil) async throws -> Any? {
        var comps = URLComponents(url: Backend.baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Backend.publishableKey, forHTTPHeaderField: "apikey")
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { req.httpBody = try? JSONSerialization.data(withJSONObject: body) }
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) } catch { throw Failure.network }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            switch status {
            case 429: throw Failure.rateLimited
            case 400, 401, 403, 422:
                throw path.hasSuffix("otp") ? Failure.invalidEmail : (path.hasSuffix("verify") ? Failure.invalidCode
                                                                                                 : Failure.server(status))
            default: throw Failure.server(status)
            }
        }
        return data.isEmpty ? nil : try? JSONSerialization.jsonObject(with: data)
    }
}

/// Sessão guardada no Keychain (nunca no UserDefaults). Uma por bundle id, pra
/// o bundle de teste não misturar com o de produção.
enum SessionStore {
    static var service: String { (Bundle.main.bundleIdentifier ?? "app.harbofly") + ".account" }
    private static let account = "session"

    static func load() -> AccountSession? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service, kSecAttrAccount as String: account,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(AccountSession.self, from: data)
    }

    @discardableResult
    static func save(_ s: AccountSession) -> Bool {
        guard let data = try? JSONEncoder().encode(s) else { return false }
        clear()
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service, kSecAttrAccount as String: account,
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                                kSecValueData as String: data]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    /// Há sessão guardada? (sem ler o conteúdo; usado pelo analytics: só 0/1)
    static var hasSession: Bool { load() != nil }

    static func clear() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}

/// Estado da conta pra UI. Tudo no main actor; rede via async.
@MainActor
final class AccountManager: ObservableObject {
    enum Phase: Equatable { case signedOut, codeSent(String), signedIn }

    @Published private(set) var session: AccountSession? = SessionStore.load()
    @Published var phase: Phase
    @Published var busy = false
    @Published var error: AuthAPI.Failure?
    @Published var lastSync: Date?
    @Published var marketingOptIn = false

    private var observer: NSObjectProtocol?
    private var pendingSync: Task<Void, Never>?

    init() {
        phase = SessionStore.load() == nil ? .signedOut : .signedIn
        // Limpeza nova → sobe (com respiro: várias limpezas seguidas viram um sync só).
        observer = NotificationCenter.default.addObserver(forName: CleanLog.didChange, object: nil,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleSync() }
        }
        if session != nil && AccountFeature.enabled { scheduleSync(delay: 5) }
    }

    func scheduleSync(delay: Double = 10) {
        guard isSignedIn, AccountFeature.enabled else { return }
        pendingSync?.cancel()
        pendingSync = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    var isSignedIn: Bool { session != nil }

    func sendCode(email raw: String) async {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.looksLikeEmail(email) else { error = .invalidEmail; return }
        busy = true; defer { busy = false }
        do {
            try await AuthAPI.sendCode(email: email)
            error = nil
            phase = .codeSent(email)
            Analytics.account("code_sent")
        } catch let e as AuthAPI.Failure { fail(e, step: "send_code") } catch { fail(.network, step: "send_code") }
    }

    /// Erro de login pra UI e pro analytics (só o tipo e a etapa).
    private func fail(_ e: AuthAPI.Failure, step: String) {
        error = e
        Analytics.failure("account", reason: "\(step):\(Self.reason(e))")
    }

    nonisolated static func reason(_ e: AuthAPI.Failure) -> String {
        switch e {
        case .invalidEmail: return "invalid_email"
        case .invalidCode: return "invalid_code"
        case .rateLimited: return "rate_limited"
        case .network: return "network"
        case .server(let code): return "http_\(code)"
        }
    }

    func verify(code raw: String, marketing: Bool) async {
        guard case .codeSent(let email) = phase else { return }
        let code = raw.filter(\.isNumber)
        guard code.count >= 6 else { error = .invalidCode; return }
        busy = true; defer { busy = false }
        do {
            let s = try await AuthAPI.verify(email: email, code: code)
            SessionStore.save(s)
            session = s
            error = nil
            phase = .signedIn
            marketingOptIn = marketing
            Analytics.account("signed_in")
            if marketing { Analytics.account("marketing_opt_in") }
            await SyncEngine.saveProfile(self, marketing: marketing)
            await sync()
        } catch let e as AuthAPI.Failure { fail(e, step: "verify") } catch { fail(.network, step: "verify") }
    }

    func cancelCode() { phase = .signedOut; error = nil }

    /// Token válido (renova se faltar menos de 2 min). nil = sessão perdida.
    func validToken() async -> String? {
        guard var s = session else { return nil }
        if s.expiresAt - Date().timeIntervalSince1970 < 120 {
            do {
                s = try await AuthAPI.refresh(s)
                SessionStore.save(s)
                session = s
            } catch AuthAPI.Failure.network {
                return nil                       // offline: tenta na próxima
            } catch {
                Analytics.failure("account", reason: "refresh_rejected")
                signOutLocally()                 // refresh recusado: sessão revogada
                return nil
            }
        }
        return s.accessToken
    }

    func sync() async {
        guard isSignedIn, !busy else { return }
        if await SyncEngine.run(self) { lastSync = Date() }
    }

    func setMarketing(_ on: Bool) async {
        marketingOptIn = on
        Analytics.account(on ? "marketing_opt_in" : "marketing_opt_out")
        await SyncEngine.saveProfile(self, marketing: on)
    }

    func signOut() async {
        if let s = session { await AuthAPI.signOut(s) }
        Analytics.account("signed_out")
        signOutLocally()
    }

    /// Exclui a conta no servidor (cascata apaga Macs e histórico) e sai.
    func deleteAccount() async -> Bool {
        guard let token = await validToken() else { return false }
        busy = true; defer { busy = false }
        do {
            try await AuthAPI.post("rest/v1/rpc/harbofly_delete_account", [:], token: token)
            Analytics.account("deleted")
            signOutLocally()
            return true
        } catch {
            fail((error as? AuthAPI.Failure) ?? .network, step: "delete")
            return false
        }
    }

    private func signOutLocally() {
        SessionStore.clear()
        RemoteLog.clear()
        session = nil
        phase = .signedOut
        lastSync = nil
    }

    static func looksLikeEmail(_ s: String) -> Bool {
        s.count <= 254 && s.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil
    }
}
