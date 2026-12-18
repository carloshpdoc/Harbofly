import SwiftUI

// MARK: - Aba "Em execução"

/// Sobras de dev em execução: dev servers e MCPs órfãos (🟢), sessões de
/// agente antigas, daemons de build e simuladores ligados (🟡). Encerrar pede
/// saída normal (SIGTERM / simctl shutdown); forçar só com um segundo clique.
struct DevProcessesView: View {
    @ObservedObject var manager: DevProcessesManager
    @AppStorage(Prefs.language) private var language = "system"
    /// Item aguardando confirmação (cautela pede confirmação; forçar também).
    @State private var confirm: (item: DevProcesses.Item, force: Bool)?
    /// Confirmação do "encerrar todos os órfãos".
    @State private var confirmAll = false
    /// Itens com a lista de processos filhos aberta.
    @State private var expanded = Set<String>()
    /// Item em destaque no painel: o último clicado; sem clique, o que mais usa memória.
    @State private var focusID: String?

    /// Item que já saiu da lista (encerrado) não passa o destaque para outro: o
    /// botão ficaria no mesmo lugar, e um segundo clique encerraria o vizinho.
    private var focused: DevProcesses.Item? {
        if let focusID { return manager.items.first { $0.id == focusID } }
        return manager.items.max { $0.footprint < $1.footprint }
    }

    private var safe: [DevProcesses.Item] { manager.items.filter { $0.tier == .safe } }
    private var caution: [DevProcesses.Item] { manager.items.filter { $0.tier == .caution } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.procIntro).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ListWithInspector {
                processList
            } inspector: {
                processPanel
            }
        }
        .onAppear {
            Analytics.featureUsed("dev_processes")
            manager.scan()
        }
        .onChange(of: confirm?.item.id) { _, id in
            if id != nil, let c = confirm { Analytics.devProcessConfirm("shown", kind: c.item.kind, force: c.force) }
        }
        .onChange(of: focusID) { _, id in if id != nil { Analytics.panelAction("processes", "focus") } }
        .overlay {
            if let c = confirm { confirmCard(c.item, force: c.force) }
            else if confirmAll { confirmAllCard }
        }
    }

    private var processList: some View {
        VStack(alignment: .leading, spacing: 10) {
            if manager.scanning && !manager.scannedOnce {
                VStack(spacing: 10) { Spacer(); ProgressView()
                    Text(L10n.scanning).font(.caption).foregroundStyle(.secondary); Spacer() }
                    .frame(maxWidth: .infinity, minHeight: 440)
            } else if manager.items.isEmpty {
                Text(L10n.procNothing).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 440)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if !safe.isEmpty {
                            header("🟢 " + L10n.procSafeGroup, safe)
                            ForEach(safe) { row($0) }
                        }
                        if !caution.isEmpty {
                            header("🟡 " + L10n.procCautionGroup, caution)
                            ForEach(caution) { row($0) }
                        }
                    }
                    .padding(.trailing, 4)
                }
                .frame(minHeight: 240, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Button(L10n.rescan) { manager.scan() }.disabled(manager.scanning)
                if manager.scanning { ProgressView().controlSize(.small) }
                Spacer()
                if safe.count > 1 {
                    Button(L10n.procStopAllSafe(safe.count)) { confirmAll = true }
                    .buttonStyle(.borderedProminent).tint(.green)
                }
            }
        }
    }

    /// Painel: quem é o processo, quanto ele e os filhos usam, e o botão de
    /// encerrar com as mesmas regras da linha (cautela pede confirmação).
    @ViewBuilder
    private var processPanel: some View {
        if let item = focused {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: icon(item.kind)).foregroundStyle(.secondary)
                    Text(item.title).font(.headline).lineLimit(2)
                }
                let sub = [item.project, item.ageSeconds >= 3_600 ? L10n.procAge(ageText(item.ageSeconds)) : nil]
                    .compactMap { $0 }
                if !sub.isEmpty {
                    Text(sub.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
                if item.footprint > 0 {
                    Text(fmt(item.footprint)).font(.title3.bold().monospacedDigit())
                    if item.processCount > 1 {
                        Text(L10n.procOwnPlusChildren(own: fmt(item.ownFootprint),
                                                      children: fmt(max(0, item.footprint - item.ownFootprint))))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !item.members.isEmpty {
                    Divider()
                    // Os maiores grupos e o resto numa linha: com 56 filhos a lista
                    // empurrava a dica e o botão para fora da tela (2026-12-17).
                    let top = Array(item.members.prefix(Self.panelGroups))
                    let rest = item.members.dropFirst(Self.panelGroups)
                    ForEach(top) { m in memberRow(m.count, m.title, m.footprint) }
                    if !rest.isEmpty {
                        memberRow(rest.reduce(0) { $0 + $1.count }, L10n.procOtherChildren,
                                  rest.reduce(Int64(0)) { $0 + $1.footprint })
                    }
                }
                if item.kind == .agentSession && item.processCount > 1 {
                    Text(L10n.procAgentTip).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                stopButton(item).frame(maxWidth: .infinity)
            }
            .inspectorCard()
        } else if !manager.items.isEmpty {
            Text(L10n.procPanelHint).font(.callout).foregroundStyle(.secondary)
        }
    }

    /// Grupos de processos filhos mostrados no painel antes de juntar o resto.
    static let panelGroups = 6

    private func memberRow(_ count: Int, _ title: String, _ footprint: Int64) -> some View {
        HStack(spacing: 6) {
            Text("\(count)×").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 26, alignment: .trailing)
            Text(title).font(.caption).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            if footprint > 0 {
                Text(fmt(footprint)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    /// O mesmo botão da linha: seguro encerra direto, cautela confirma, teimoso força.
    @ViewBuilder
    private func stopButton(_ item: DevProcesses.Item) -> some View {
        if manager.stopping.contains(item.id) {
            ProgressView().controlSize(.small)
        } else if manager.stubborn.contains(item.id) {
            Button {
                focusID = item.id
                confirm = (item, true)
            } label: { Text(L10n.procForce).frame(maxWidth: .infinity) }
                .tint(.red)
        } else {
            Button {
                focusID = item.id
                if item.tier == .safe { manager.stop(item) } else { confirm = (item, false) }
            } label: {
                Text(item.kind == .simulator ? L10n.procShutdown : L10n.procStop).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(item.tier == .safe ? .green : .orange)
        }
    }

    private func header(_ title: String, _ items: [DevProcesses.Item]) -> some View {
        let mem = items.reduce(Int64(0)) { $0 + $1.footprint }
        return Text("\(title) · \(items.count)" + (mem > 0 ? " · \(fmt(mem))" : ""))
            .font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 6)
    }

    private func row(_ item: DevProcesses.Item) -> some View {
        let busy = manager.stopping.contains(item.id)
        let stubborn = manager.stubborn.contains(item.id)
        return HStack(spacing: 10) {
            Image(systemName: icon(item.kind)).foregroundStyle(.secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(item.title).font(.body).lineLimit(1)
                    if let p = item.project {
                        Text(p).font(.caption).padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.gray.opacity(0.15), in: Capsule())
                    }
                }
                Text(detail(item)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if item.processCount > 1 { childrenToggle(item) }
                if manager.failed.contains(item.id) {
                    Text(L10n.procFailed).font(.caption).foregroundStyle(.red)
                }
            }
            Spacer()
            if item.footprint > 0 {
                Text(fmt(item.footprint)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    .help(L10n.procMemoryHelp)
            }
            if busy {
                ProgressView().controlSize(.small)
            } else if stubborn {
                Button(L10n.procForce) { confirm = (item, true) }.tint(.red)
            } else {
                Button(item.kind == .simulator ? L10n.procShutdown : L10n.procStop) {
                    if item.tier == .safe { manager.stop(item) } else { confirm = (item, false) }
                }
            }
        }
        .padding(8)
        .background(focused?.id == item.id ? Color.accentColor.opacity(0.12) : Color.gray.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { focusID = item.id }
    }

    /// "▸ 29 processos filhos · 2,3 GB": abre a lista dos filhos agrupados por
    /// nome (quase sempre servidores MCP que a sessão abriu).
    private func childrenToggle(_ item: DevProcesses.Item) -> some View {
        let open = expanded.contains(item.id)
        return VStack(alignment: .leading, spacing: 3) {
            Button {
                if open { expanded.remove(item.id) } else { expanded.insert(item.id) }
            } label: {
                Label(L10n.procChildren(item.processCount - 1, size: fmt(max(0, item.footprint - item.ownFootprint))),
                      systemImage: open ? "chevron.down" : "chevron.right")
                    .font(.caption)
            }
            .buttonStyle(.plain).foregroundStyle(.blue)
            if open {
                ForEach(item.members) { m in
                    HStack(spacing: 6) {
                        Text("\(m.count)×").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                            .frame(width: 22, alignment: .trailing)
                        Text(m.title).font(.caption2).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 6)
                        if m.footprint > 0 {
                            Text(fmt(m.footprint)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.leading, 4)
            }
        }
    }

    private func icon(_ k: DevProcesses.Kind) -> String {
        switch k {
        case .orphanServer: return "network"
        case .orphanAgentHelper: return "puzzlepiece.extension"
        case .agentSession: return "terminal"
        case .buildDaemon: return "hammer"
        case .simulator: return "iphone"
        }
    }

    private func detail(_ i: DevProcesses.Item) -> String {
        var parts: [String] = [L10n.procKind(i.kind)]
        if !i.ports.isEmpty { parts.append(i.ports.map { ":\($0)" }.joined(separator: " ")) }
        if i.ageSeconds >= 3_600 { parts.append(L10n.procAge(ageText(i.ageSeconds))) }
        if i.processCount > 1 { parts.append(L10n.procOwnMemory(fmt(i.ownFootprint))) }
        return parts.joined(separator: " · ")
    }

    private func ageText(_ s: Double) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = s >= 86_400 ? [.day] : [.hour]
        f.unitsStyle = .short
        var cal = Calendar.current; cal.locale = L10n.locale
        f.calendar = cal
        return f.string(from: s) ?? ""
    }

    private var confirmAllCard: some View {
        let list = safe
        return ZStack {
            Color.black.opacity(0.4)
            VStack(spacing: 12) {
                Text(L10n.procStopAllSafe(list.count) + "?").font(.headline)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(list) { i in
                        Text("• \(i.title)" + (i.project.map { " (\($0))" } ?? ""))
                            .font(.callout).lineLimit(1)
                    }
                }
                Text(L10n.procWarning(.orphanServer)).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(role: .destructive) {
                    Analytics.featureUsed("dev_processes_stop_all")
                    list.forEach { manager.stop($0) }
                    confirmAll = false
                } label: { Text(L10n.procStop).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(.orange)
                Button(L10n.cancel) { confirmAll = false }
            }
            .padding(22).frame(width: 320)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func confirmCard(_ item: DevProcesses.Item, force: Bool) -> some View {
        ZStack {
            Color.black.opacity(0.4)
            VStack(spacing: 12) {
                Text(force ? L10n.procForceTitle(item.title) : L10n.procStopTitle(item.title))
                    .font(.headline).multilineTextAlignment(.center)
                Text(force ? L10n.procForceWarning : L10n.procWarning(item.kind))
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if !item.ports.isEmpty {
                    Text(L10n.procPortsInUse(item.ports.map { ":\($0)" }.joined(separator: " ")))
                        .font(.callout).foregroundStyle(.orange).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.children.isEmpty {
                    Text(L10n.procAlsoStops(item.children.joined(separator: ", ")))
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(role: .destructive) {
                    manager.stop(item, force: force)
                    confirm = nil
                } label: {
                    Text(force ? L10n.procForce : (item.kind == .simulator ? L10n.procShutdown : L10n.procStop))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(force ? .red : .orange)
                Button(L10n.cancel) {
                    Analytics.devProcessConfirm("cancelled", kind: item.kind, force: force)
                    confirm = nil
                }
            }
            .padding(22).frame(width: 320)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
