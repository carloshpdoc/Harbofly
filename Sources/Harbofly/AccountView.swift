import SwiftUI
import AppKit

/// A conta só aparece quando o backend estiver pronto (tabelas e e-mail com
/// código no Supabase). Até lá, dá pra ligar num bundle de teste com
/// `defaults write app.harbofly.dev accountEnabled -bool YES`.
enum AccountFeature {
    static let live = false
    static var enabled: Bool { live || UserDefaults.standard.bool(forKey: Prefs.accountEnabled) }
}

/// Cartão "Sincronizar entre Macs (opcional)" no fim da aba Histórico.
struct AccountSection: View {
    @ObservedObject var account: AccountManager
    @AppStorage(Prefs.language) private var language = "system"
    @State private var email = ""
    @State private var code = ""
    @State private var marketing = false
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L10n.accTitle, systemImage: "arrow.triangle.2.circlepath").font(.callout.bold())
            switch account.phase {
            case .signedOut: signedOut
            case .codeSent(let to): codeSent(to)
            case .signedIn: signedIn
            }
            if let e = account.error {
                Text(message(e)).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        .onAppear {
            if account.isSignedIn { Task { await account.sync() } }
            else { Analytics.account("prompt_shown") }
        }
    }

    private var signedOut: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.accPitch).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.accWhatSyncs).font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField(L10n.accEmailPlaceholder, text: $email)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await account.sendCode(email: email) } }
                Button(L10n.accSendCode) { Task { await account.sendCode(email: email) } }
                    .disabled(account.busy || email.isEmpty)
            }
            Toggle(L10n.accMarketing, isOn: $marketing).font(.caption).toggleStyle(.checkbox)
        }
    }

    private func codeSent(_ to: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.accCodeSent(to)).font(.caption).foregroundStyle(.secondary)
            HStack {
                TextField("123456", text: $code)
                    .textFieldStyle(.roundedBorder).frame(width: 110)
                    .onSubmit { Task { await account.verify(code: code, marketing: marketing) } }
                Button(L10n.accSignIn) { Task { await account.verify(code: code, marketing: marketing) } }
                    .buttonStyle(.borderedProminent).disabled(account.busy || code.isEmpty)
                Button(L10n.accChangeEmail) { code = ""; account.cancelCode() }
                if account.busy { ProgressView().controlSize(.small) }
            }
        }
    }

    private var signedIn: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.accSignedInAs(account.session?.email ?? "")).font(.caption)
            HStack(spacing: 8) {
                Text(account.lastSync.map { L10n.accSyncedAt($0.formatted(date: .omitted, time: .shortened)) }
                     ?? L10n.accNotSynced)
                    .font(.caption2).foregroundStyle(.secondary)
                Button(L10n.accSyncNow) { Task { await account.sync() } }.font(.caption).disabled(account.busy)
            }
            Toggle(L10n.accMarketing, isOn: Binding(
                get: { account.marketingOptIn },
                set: { v in Task { await account.setMarketing(v) } }
            )).font(.caption).toggleStyle(.checkbox)
            HStack {
                Button(L10n.accExport) { Task { await export() } }.font(.caption)
                Button(L10n.accSignOut) { Task { await account.signOut() } }.font(.caption)
                Spacer()
                Button(L10n.accDelete, role: .destructive) { confirmDelete = true }.font(.caption)
            }
            if confirmDelete {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.accDeleteWarning).font(.caption).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button(L10n.accDeleteConfirm, role: .destructive) {
                            Task { _ = await account.deleteAccount(); confirmDelete = false }
                        }
                        .buttonStyle(.borderedProminent).tint(.red)
                        Button(L10n.cancel) { confirmDelete = false }
                    }
                }
            }
        }
    }

    private func export() async {
        guard let data = await SyncEngine.export(account) else { account.error = .network; return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "harbofly-account.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url, options: .atomic)
        Analytics.account("exported")
    }

    private func message(_ e: AuthAPI.Failure) -> String {
        switch e {
        case .invalidEmail: return L10n.accErrEmail
        case .invalidCode: return L10n.accErrCode
        case .rateLimited: return L10n.accErrRate
        case .network, .server: return L10n.accErrNetwork
        }
    }
}
