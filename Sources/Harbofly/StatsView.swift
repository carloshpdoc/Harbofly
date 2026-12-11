import SwiftUI
import AppKit

// MARK: - Card de compartilhamento (estilo compartilhado)

/// Cards 1200×675 (proporção OG/Twitter) com o visual do site. Usado pelo
/// card pós-limpeza e pelo recap do histórico.
enum ShareCard {
    static let size = NSSize(width: 1200, height: 675)
    static let teal = NSColor(srgbRed: 0.31, green: 0.82, blue: 0.77, alpha: 1)
    static let ink = NSColor(srgbRed: 0.918, green: 0.949, blue: 1.0, alpha: 1)
    static let muted = NSColor(srgbRed: 0.56, green: 0.63, blue: 0.71, alpha: 1)
    static let gold = NSColor(srgbRed: 1.0, green: 0.80, blue: 0.35, alpha: 1)

    /// Renderiza o fundo em degradê e entrega um `draw(texto, fonte, cor, y)`
    /// centralizado horizontalmente pro chamador compor as linhas.
    static func render(_ body: (_ draw: (String, NSFont, NSColor, CGFloat) -> Void) -> Void) -> NSImage {
        let img = NSImage(size: size)
        img.lockFocus()
        NSGradient(colors: [
            NSColor(srgbRed: 0.031, green: 0.063, blue: 0.110, alpha: 1),
            NSColor(srgbRed: 0.051, green: 0.106, blue: 0.165, alpha: 1),
        ])?.draw(in: NSRect(origin: .zero, size: size), angle: 120)
        body { s, font, color, y in
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let attr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: p]
            let str = s as NSString
            let h = str.size(withAttributes: attr).height
            str.draw(in: NSRect(x: 0, y: y - h / 2, width: size.width, height: h), withAttributes: attr)
        }
        img.unlockFocus()
        return img
    }
}

/// Abre o share sheet nativo ancorado na janela ativa. Nonisolated (chamado de
/// métodos de View nonisolated); o AppKit roda dentro de `assumeIsolated` pra
/// satisfazer o strict-concurrency sem forçar os chamadores a virar @MainActor
/// (evita erro de isolamento no toolchain do CI).
func showSharePicker(_ items: [Any]) {
    MainActor.assumeIsolated {
        let picker = NSSharingServicePicker(items: items)
        if let view = NSApp.keyWindow?.contentView {
            picker.show(relativeTo: .zero, of: view, preferredEdge: .minY)
        }
    }
}

// MARK: - Painel "Histórico"

/// Estatísticas de tudo que o app já limpou, com o número que importa —
/// quanto isso custaria em SSD da Apple — e um recap compartilhável.
struct StatsView: View {
    @ObservedObject var account: AccountManager
    /// Previsão de disco cheio (vem do scanner; nil = não mostrar).
    var forecast: DiskForecast.Result? = nil
    @ObservedObject private var hibernation = HibernationManager.shared
    /// Abre o resumo do ano (overlay da janela principal).
    var openYearRecap: (YearRecap) -> Void = { _ in }
    // Re-renderiza quando uma limpeza atualiza o total ou quando o idioma muda.
    @AppStorage(Prefs.totalFreedBytes) private var totalFreedBytes = 0
    @AppStorage(Prefs.language) private var language = "system"

    var body: some View {
        let stats = CleanStats.compute()
        return VStack(spacing: 8) {
            forecastRow
            hibernatedSection
            Group {
            if stats.totalBytes <= 0 {
                VStack(spacing: 10) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 36)).foregroundStyle(.secondary)
                    Text(L10n.statsEmpty)
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                content(stats)
            }
            }
        }
    }

    /// Artefatos hibernados (zip guardado pelo app), com Restaurar. Some quando vazio.
    @ViewBuilder private var hibernatedSection: some View {
        if !hibernation.records.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(L10n.hibernatedTitle, systemImage: "archivebox").font(.caption.bold())
                ForEach(hibernation.records) { r in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                            Text(L10n.hibernatedSizes(original: fmt(r.originalBytes), archive: fmt(r.archiveBytes)))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if hibernation.busyPath == r.originalPath {
                            ProgressView().controlSize(.small)
                        } else {
                            Button(L10n.restoreAction) { hibernation.restore(r) }
                                .controlSize(.small)
                                .disabled(hibernation.busyPath != nil)
                        }
                    }
                    .help(r.originalPath)
                }
                if let err = hibernation.lastError {
                    Text(err).font(.caption2).foregroundStyle(.red)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    /// Uma linha com a previsão de disco cheio. Abaixo do limite quem fala é o
    /// alerta de disco baixo, então nada aqui.
    @ViewBuilder private var forecastRow: some View {
        let text: String? = {
            switch forecast {
            case .filling(let days, let perWeek)?: return L10n.forecastFilling(days: days, perWeek: fmt(perWeek))
            case .stable?: return L10n.forecastStable
            case .collecting(let days)?: return L10n.forecastCollecting(days: days)
            case .belowThreshold?, nil: return nil
            }
        }()
        if let text {
            Label(text, systemImage: "chart.line.downtrend.xyaxis")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
    }

    private func content(_ stats: CleanStats) -> some View {
        VStack(spacing: 12) {
            if let recap = YearRecap.current() {
                Button {
                    Analytics.yearRecap("opened", trigger: "history")
                    openYearRecap(recap)
                } label: {
                    Label(L10n.recapTitle(recap.year), systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(.teal)
            }
            // Hero: o total da vida toda.
            VStack(spacing: 2) {
                Text(fmt(stats.totalBytes))
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.teal, .green],
                                                    startPoint: .leading, endPoint: .trailing))
                Text(stats.totalIsSinceFirstEntry
                     ? L10n.statsRecoveredSince(shortDate(stats.firstTs ?? 0))
                     : L10n.statsRecoveredSoFar)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 6)

            // O "uau": o total traduzido no preço de SSD da Apple.
            if stats.savedMoney >= 1 {
                VStack(spacing: 3) {
                    Text(L10n.moneyLine(fmtMoney(stats.savedMoney)))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(SSDPricing.sourceDate.flatMap(monthName(_:)).map {
                        L10n.moneyFootnoteDated(fmtMoney(SSDPricing.current.price), $0)
                    } ?? L10n.moneyFootnote(fmtMoney(SSDPricing.current.price)))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(10)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }

            // Equivalência concreta (a melhor unidade pro tamanho).
            if stats.totalBytes >= 1_000_000_000 {
                let movies = Int(stats.totalBytes / 15_000_000_000)
                Text(movies >= 1
                     ? L10n.eqMovies(movies)
                     : L10n.eqPhotos(grouped(stats.totalBytes / 4_000_000)))
                    .font(.callout).foregroundStyle(.secondary)
            }

            if stats.cleanCount > 0 {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    tile(L10n.statsCleans, "\(stats.cleanCount)")
                    tile(L10n.statsBiggest, fmt(stats.biggestBytes))
                    tile(L10n.statsLast30d, fmt(stats.last30dBytes))
                    tile(L10n.statsTopVillain,
                         stats.topVillain.map { "\($0.name) · \(fmt($0.bytes))" } ?? "—")
                }
            }

            if let maxWeek = stats.weekly.max(), maxWeek > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.statsChartTitle).font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(0..<12, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(i == 11 ? Color.teal : Color.teal.opacity(0.45))
                                .frame(height: barHeight(stats.weekly[i], max: maxWeek))
                                .frame(maxWidth: .infinity)
                                .help(fmt(stats.weekly[i]))
                        }
                    }
                    .frame(height: 56, alignment: .bottom)
                }
                .padding(10)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            }

            Button {
                shareRecap(stats)
            } label: {
                Label(L10n.shareRecap, systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            if AccountFeature.enabled { AccountSection(account: account) }
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit()).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private func barHeight(_ v: Int64, max maxV: Int64) -> CGFloat {
        v <= 0 ? 3 : 8 + 48 * CGFloat(v) / CGFloat(maxV)
    }

    /// "2026-12" → "dez. de 2026" no idioma do app; nil se o formato não bater.
    private func monthName(_ yyyyMM: String) -> String? {
        let p = DateFormatter()
        p.locale = Locale(identifier: "en_US_POSIX")
        p.dateFormat = "yyyy-MM"
        guard let d = p.date(from: yyyyMM) else { return nil }
        return d.formatted(Date.FormatStyle().month(.abbreviated).year().locale(L10n.locale))
    }

    private func shortDate(_ ts: Double) -> String {
        Date(timeIntervalSince1970: ts).formatted(date: .abbreviated, time: .omitted)
    }

    private func grouped(_ n: Int64) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    // MARK: recap compartilhável

    private func shareRecap(_ stats: CleanStats) {
        Analytics.shared("recap")
        let image = ShareCard.render { draw in
            draw("Harbofly Recap", .monospacedSystemFont(ofSize: 30, weight: .regular), ShareCard.muted, 605)
            draw(L10n.shareCardVerb, .systemFont(ofSize: 46, weight: .medium), ShareCard.muted, 505)
            draw(fmt(stats.totalBytes), .systemFont(ofSize: 145, weight: .heavy), ShareCard.teal, 390)
            if stats.savedMoney >= 1 {
                draw(L10n.recapMoneyShort(fmtMoney(stats.savedMoney)),
                     .systemFont(ofSize: 52, weight: .semibold), ShareCard.gold, 250)
            }
            if stats.cleanCount > 0 {
                draw(L10n.recapCardFooter(count: stats.cleanCount,
                                          villain: stats.topVillain?.name ?? ""),
                     .systemFont(ofSize: 30, weight: .medium), ShareCard.ink, 160)
            }
            draw("harbofly.app", .monospacedSystemFont(ofSize: 34, weight: .regular), ShareCard.muted, 80)
        }
        let text = stats.savedMoney >= 1
            ? L10n.recapShareText(size: fmt(stats.totalBytes), usd: fmtMoney(stats.savedMoney))
            : L10n.shareText(fmt(stats.totalBytes))
        showSharePicker([image, text])
    }
}

// MARK: - Resumo do ano

/// Cartões do "Seu ano no Harbofly", um por vez, com compartilhamento no fim.
/// Só mostra cartões com dado (sem limpeza automática, o cartão dela some).
struct YearRecapView: View {
    let recap: YearRecap
    let close: () -> Void
    @State private var page = 0
    @AppStorage(Prefs.language) private var language = "system"

    private enum Card: Hashable { case total, rhythm, biggest, villain, when, auto, profile }

    private var cards: [Card] {
        var c: [Card] = [.total, .rhythm, .biggest]
        if recap.topCategory != nil { c.append(.villain) }
        if recap.topWeekday != nil, recap.topHourBucket != nil { c.append(.when) }
        if recap.autoCount > 0 { c.append(.auto) }
        c.append(.profile)
        return c
    }

    var body: some View {
        let list = cards
        let current = list[min(page, list.count - 1)]
        return VStack(spacing: 16) {
            HStack {
                Text(L10n.recapTitle(recap.year)).font(.headline)
                Spacer()
                Button { close() } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            }
            card(current)
                .frame(maxWidth: .infinity, minHeight: 230)
                .padding(16)
                .background(LinearGradient(colors: [Color.teal.opacity(0.22), Color.green.opacity(0.10)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 14))
                .id(current)
                .transition(.opacity)
            HStack(spacing: 6) {
                ForEach(0..<list.count, id: \.self) { i in
                    Circle().fill(i == page ? Color.teal : Color.secondary.opacity(0.35))
                        .frame(width: 6, height: 6)
                }
            }
            HStack {
                Button(L10n.recapBack) { go(page - 1) }.disabled(page == 0)
                Spacer()
                if page < list.count - 1 {
                    Button(L10n.recapNext) { go(page + 1) }.buttonStyle(.borderedProminent)
                } else {
                    Button { share() } label: {
                        Label(L10n.recapShareMine, systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(18)
        .frame(width: 420)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 24)
    }

    private func go(_ p: Int) {
        withAnimation(.easeInOut(duration: 0.2)) { page = max(0, min(p, cards.count - 1)) }
        Analytics.yearRecap("card", trigger: "\(page + 1)")
    }

    @ViewBuilder private func card(_ c: Card) -> some View {
        switch c {
        case .total:
            big(fmt(recap.totalBytes), L10n.recapFreed,
                [moneyLine, L10n.recapHistoryStarts(date(recap.firstTs))].compactMap { $0 })
        case .rhythm:
            big("\(recap.cleanCount)", L10n.recapRhythmTitle,
                [L10n.recapRhythm(count: recap.cleanCount, days: recap.activeDays),
                 recap.topMonth.map { L10n.recapTopMonth(monthName($0)) }].compactMap { $0 })
        case .biggest:
            big(fmt(recap.biggestBytes), L10n.statsBiggest, [L10n.recapBiggestOn(date(recap.biggestTs))])
        case .villain:
            big(recap.topCategory ?? "—", L10n.recapVillainTitle, [fmt(recap.topCategoryBytes)])
        case .when:
            big(weekdayName(recap.topWeekday ?? 1), L10n.recapWhenTitle,
                [recap.topHourBucket.map { L10n.recapBucket($0) }].compactMap { $0 })
        case .auto:
            big("\(recap.autoCount)×", L10n.recapAutoTitle,
                [L10n.recapAuto(count: recap.autoCount, size: fmt(recap.autoBytes))])
        case .profile:
            big(profileEmoji, L10n.recapProfileTitle, [L10n.recapProfile(recap.profile)])
        }
    }

    private func big(_ value: String, _ title: String, _ lines: [String]) -> some View {
        VStack(spacing: 10) {
            Text(title).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text(value)
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.teal, .green], startPoint: .leading, endPoint: .trailing))
                .lineLimit(1).minimumScaleFactor(0.4)
            ForEach(lines, id: \.self) { l in
                Text(l).font(.callout).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var moneyLine: String? {
        let v = Double(recap.totalBytes) * SSDPricing.perByte
        return v >= 1 ? L10n.recapMoneyShort(fmtMoney(v)) : nil
    }

    private var profileEmoji: String {
        switch recap.profile {
        case .apple: return "🍎"
        case .web: return "🌐"
        case .ai: return "🤖"
        case .general: return "🧰"
        }
    }

    private func date(_ ts: Double) -> String {
        Date(timeIntervalSince1970: ts).formatted(Date.FormatStyle(date: .abbreviated, time: .omitted)
            .locale(L10n.locale))
    }

    private func monthName(_ m: Int) -> String {
        var cal = Calendar.current; cal.locale = L10n.locale
        return cal.standaloneMonthSymbols[(m - 1 + 12) % 12]
    }

    private func weekdayName(_ w: Int) -> String {
        var cal = Calendar.current; cal.locale = L10n.locale
        return cal.standaloneWeekdaySymbols[(w - 1 + 7) % 7]
    }

    private func share() {
        Analytics.yearRecap("shared")
        Analytics.shared("year_recap")
        let r = recap
        let image = ShareCard.render { draw in
            draw(L10n.recapTitle(r.year), .monospacedSystemFont(ofSize: 34, weight: .regular), ShareCard.muted, 605)
            draw(fmt(r.totalBytes), .systemFont(ofSize: 145, weight: .heavy), ShareCard.teal, 470)
            draw(L10n.recapFreed, .systemFont(ofSize: 40, weight: .medium), ShareCard.muted, 355)
            draw(L10n.recapRhythm(count: r.cleanCount, days: r.activeDays),
                 .systemFont(ofSize: 36, weight: .semibold), ShareCard.ink, 270)
            if let v = r.topCategory {
                draw("\(L10n.recapVillainTitle): \(v)", .systemFont(ofSize: 32, weight: .medium), ShareCard.gold, 200)
            }
            draw("harbofly.app", .monospacedSystemFont(ofSize: 34, weight: .regular), ShareCard.muted, 80)
        }
        showSharePicker([image, L10n.recapYearShareText(year: r.year, size: fmt(r.totalBytes))])
    }
}

extension YearRecap {
    /// Recap da temporada atual (dez do ano / jan seguinte) a partir do histórico local.
    static func current(now: Date = Date()) -> YearRecap? {
        guard let y = seasonYear(now: now) else { return nil }
        return compute(year: y, entries: CleanLog.allEntries(), scans: ScanLog.timestamps())
    }
}
