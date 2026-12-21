import SwiftUI
import AppKit

// MARK: - Geometria do gráfico de pizza

/// Uma fatia: anel `depth` (1 = o de dentro), de `start` a `end` em fração da volta.
struct MapSegment: Identifiable, Equatable {
    enum Kind: Equatable { case node, other }
    let id: String
    /// Caminho do nó (na fatia "itens menores", o da pasta-mãe).
    let path: String
    let depth: Int
    let start: Double
    let end: Double
    let kind: Kind
    /// Posição entre os irmãos: alterna o tom para fatias vizinhas não se fundirem.
    let index: Int
    /// Espaço e número de itens da fatia ("itens menores" junta vários).
    let bytes: Int64
    let count: Int
}

enum Sunburst {
    /// Anéis em volta do centro. Mais que isso, as fatias externas ficam finas
    /// demais numa janela de 470 pt; clicar desce um nível.
    static let rings = 4
    /// Fatia menor que ~1° não se vê nem se acerta com o mouse: entra em "itens menores".
    static let minSweep = 0.003
    /// Raio do centro em relação ao raio total.
    static let centerRatio: CGFloat = 0.30

    static func segments(_ root: MapNode) -> [MapSegment] {
        var out: [MapSegment] = []
        func lay(_ node: MapNode, depth: Int, start: Double, span: Double) {
            guard node.bytes > 0, span > 0 else { return }
            var a = start
            var rest = node.bytes
            var restCount = node.otherCount
            for (i, c) in node.children.enumerated() where c.bytes > 0 {
                let sweep = span * Double(c.bytes) / Double(node.bytes)
                // Em ordem decrescente: daqui em diante tudo é menor ainda.
                if sweep < minSweep { restCount += node.children.count - i; break }
                out.append(MapSegment(id: c.path, path: c.path, depth: depth, start: a, end: a + sweep,
                                      kind: .node, index: i, bytes: c.bytes, count: 1))
                if depth < rings && c.isDirectory { lay(c, depth: depth + 1, start: a, span: sweep) }
                a += sweep
                rest -= c.bytes
            }
            let sweep = span * Double(max(0, rest)) / Double(node.bytes)
            if sweep >= minSweep {
                out.append(MapSegment(id: node.path + "\u{0}other", path: node.path, depth: depth,
                                      start: a, end: a + sweep, kind: .other, index: -1,
                                      bytes: max(0, rest), count: restCount))
            }
        }
        lay(root, depth: 1, start: 0, span: 1)
        return out
    }

    /// Raio total, raio do centro e largura de cada anel para um tamanho de tela.
    static func radii(_ size: CGSize) -> (outer: CGFloat, center: CGFloat, ring: CGFloat) {
        let outer = min(size.width, size.height) / 2 - 3
        let center = outer * centerRatio
        return (outer, center, (outer - center) / CGFloat(rings))
    }

    /// O que está sob o ponto: nil fora do gráfico, `.center` no miolo.
    enum Hit: Equatable { case center, segment(MapSegment) }
    static func hit(_ p: CGPoint, in size: CGSize, segments: [MapSegment]) -> Hit? {
        let (outer, center, ring) = radii(size)
        let dx = p.x - size.width / 2, dy = p.y - size.height / 2
        let r = (dx * dx + dy * dy).squareRoot()
        if r <= center { return .center }
        guard r <= outer else { return nil }
        let depth = Int((r - center) / ring) + 1
        // Ângulo a partir do topo, no sentido horário (y cresce para baixo na tela).
        var f = (atan2(Double(dy), Double(dx)) + .pi / 2) / (2 * .pi)
        if f < 0 { f += 1 }
        return segments.first { $0.depth == depth && f >= $0.start && f < $0.end }.map { .segment($0) }
    }

    static func path(_ s: MapSegment, in size: CGSize) -> Path {
        let (_, center, ring) = radii(size)
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let inner = center + CGFloat(s.depth - 1) * ring
        let outerR = inner + ring
        let a0 = Angle.radians(s.start * 2 * .pi - .pi / 2)
        let a1 = Angle.radians(s.end * 2 * .pi - .pi / 2)
        var p = Path()
        p.addArc(center: c, radius: outerR, startAngle: a0, endAngle: a1, clockwise: false)
        p.addArc(center: c, radius: inner, startAngle: a1, endAngle: a0, clockwise: true)
        p.closeSubpath()
        return p
    }
}

// MARK: - O que a limpeza sabe de cada caminho

/// Itens da lista de limpeza indexados por caminho: dá a cor de cada fatia.
struct MapKnowledge {
    struct Entry {
        let path: String
        let tier: Tier
        let bytes: Int64
        let target: CleanTarget
        /// Quanto deste item não está em outro item da limpeza dentro dele.
        var own: Int64
    }
    private(set) var entries: [Entry] = []

    /// `home`: item que aponta para a home ou acima dela não diz nada do que há
    /// dentro (a linha do espaço purgeável usa a home como endereço) e pintaria
    /// a pizza inteira de uma cor.
    init(_ targets: [CleanTarget] = [], home: String = NSHomeDirectory()) {
        entries = targets.compactMap {
            // Observada é escolha do usuário, não algo que a limpeza sabe da pasta.
            guard $0.tier != .watched else { return nil }
            let path = Self.normalize($0.url.path)
            guard path != "/", path != home, !home.hasPrefix(path + "/") else { return nil }
            return Entry(path: path, tier: $0.tier, bytes: $0.bytes, target: $0, own: $0.bytes)
        }
        // Item dentro de outro: um worktree informativo de 4,71 GB já inclui o
        // `Tuist/.build` seguro de 3,9 GB, e o detalhe somava os dois. Se o de fora
        // é maior ou igual à soma dos de dentro, ele os inclui e fica só com o
        // resto. Se é menor, foi medido sem eles ("Application Support" é o resto
        // fora dos apps listados) e os dois contam inteiros.
        var inner = [Int64](repeating: 0, count: entries.count)
        for (i, e) in entries.enumerated() {
            if let p = parent(of: i) { inner[p] += e.bytes }
        }
        // A ignorada pelo git já chega sem o que tem dentro (reconcileGitIgnored).
        for i in entries.indices where inner[i] > 0 && entries[i].bytes >= inner[i] && !entries[i].target.isGitIgnored {
            entries[i].own = entries[i].bytes - inner[i]
        }
    }

    /// O item mais de dentro que contém o item `i` (o pai direto).
    private func parent(of i: Int) -> Int? {
        let p = entries[i].path
        var best: Int?
        for (j, e) in entries.enumerated() where j != i && p.hasPrefix(e.path + "/") {
            if best.map({ e.path.count > entries[$0].path.count }) ?? true { best = j }
        }
        return best
    }

    /// /var e /tmp são links para /private no macOS; o mapa usa o caminho real.
    /// Pasta do volume de dados medida pelo caminho dele (/System/Volumes/Data/…)
    /// é a mesma que a limpeza vê sem o prefixo.
    static func normalize(_ path: String) -> String {
        var path = path
        let data = DiskVolumes.dataRoot + "/"
        if path.hasPrefix(data) { path = "/" + path.dropFirst(data.count) }
        for (link, real) in [("/var/", "/private/var/"), ("/tmp/", "/private/tmp/")] where path.hasPrefix(link) {
            return real + path.dropFirst(link.count)
        }
        return path
    }

    /// O item da limpeza que é este caminho ou que o contém; o mais de dentro,
    /// quando há um dentro do outro.
    func owner(of path: String) -> Entry? {
        let path = Self.normalize(path)
        var best: Entry?
        for e in entries where path == e.path || path.hasPrefix(e.path + "/") {
            if best.map({ e.path.count > $0.path.count }) ?? true { best = e }
        }
        return best
    }

    /// Bytes que a limpeza conhece dentro do caminho, por tier, sem contar duas
    /// vezes o que está dentro de outro item.
    func inside(_ path: String) -> [Tier: Int64] {
        let path = Self.normalize(path)
        let prefix = path.hasSuffix("/") ? path : path + "/"
        var out: [Tier: Int64] = [:]
        for e in entries where e.path.hasPrefix(prefix) && e.own > 0 { out[e.tier, default: 0] += e.own }
        return out
    }
}

/// Cores do mapa: verde, amarelo e azul são os tiers da limpeza; cinza é arquivo
/// do usuário, que o app não mexe. Pasta com itens conhecidos dentro puxa para a
/// cor do tier que mais pesa nela, na proporção do espaço, então dá para ver do
/// centro onde está o que se recupera. Só o que mais pesa: misturar os três dava
/// um verde-acinzentado que não está na legenda (visto na tela em 2026-12-16).
enum MapPalette {
    typealias RGB = (r: Double, g: Double, b: Double)
    static let neutral: RGB = (0.56, 0.58, 0.63)
    /// Volumes do macOS no disco inteiro: nem tier nem arquivo do usuário.
    static let system: RGB = (0.36, 0.38, 0.46)
    /// O que o disco usa e o mapa não leu: quase transparente, como "medindo".
    static let unreadOpacity = 0.15
    static func rgb(_ tier: Tier) -> RGB {
        switch tier {
        case .safe: return (0.20, 0.72, 0.36)
        case .caution: return (0.96, 0.76, 0.16)
        case .info, .watched: return (0.30, 0.56, 0.92)
        }
    }
    static func color(_ c: RGB, opacity: Double = 1) -> Color {
        Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: opacity)
    }

    static func color(for s: MapSegment, node: MapNode?, known: MapKnowledge) -> Color {
        let fade = 1 - 0.1 * Double(s.depth - 1)
        guard s.kind == .node, let node else { return color(neutral, opacity: 0.28) }
        if node.status == .pending { return color(neutral, opacity: 0.15) }
        switch node.kind {
        case .systemVolume, .swapVolume, .otherVolumes: return color(system, opacity: fade)
        case .unmeasured: return color(neutral, opacity: unreadOpacity)
        default: break
        }
        if let owner = known.owner(of: node.path) { return color(rgb(owner.tier), opacity: fade) }
        // Vizinhas alternam um pouco o tom do cinza.
        let shade = s.index % 2 == 0 ? 0.0 : 0.06
        var mix: RGB = (neutral.r + shade, neutral.g + shade, neutral.b + shade)
        guard node.bytes > 0,
              let top = known.inside(node.path).max(by: { $0.value < $1.value }) else {
            return color(mix, opacity: fade)
        }
        let f = min(1, Double(top.value) / Double(node.bytes))
        let t = rgb(top.key)
        mix = (mix.r + (t.r - mix.r) * f, mix.g + (t.g - mix.g) * f, mix.b + (t.b - mix.b) * f)
        return color(mix, opacity: fade)
    }
}

// MARK: - Aba Mapa

struct DiskMapView: View {
    @ObservedObject var mapper: DiskMapper
    let targets: [CleanTarget]
    /// Abre a aba Limpeza buscando por este texto.
    /// Na janela larga: pizza grande à esquerda, detalhe e lista à direita.
    var wide = false
    let showInCleaner: (String) -> Void

    /// Caminho da pasta no centro (nil = a raiz).
    @State private var focus: String?
    @State private var hovered: Hover?
    @State private var selected: String?
    @State private var segments: [MapSegment] = []
    @State private var colors: [String: Color] = [:]
    @State private var known = MapKnowledge()

    private enum Hover: Equatable { case center, segment(MapSegment), row(String) }
    private var chartSide: CGFloat { wide ? 440 : 300 }
    private var listRows: Int { wide ? 24 : 12 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let root = mapper.root {
                let center = root.find(focus ?? root.path) ?? root
                breadcrumb(root, center)
                if wide {
                    HStack(alignment: .top, spacing: 24) {
                        VStack(spacing: 14) {
                            chart(center)
                            legend
                        }
                        .frame(width: chartSide + 20)
                        VStack(alignment: .leading, spacing: 10) {
                            detail(root, center)
                            Divider()
                            childrenList(center)
                            notMeasured(root)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    chart(center).frame(maxWidth: .infinity)
                    detail(root, center)
                    legend
                    Divider()
                    childrenList(center)
                    notMeasured(root)
                }
            } else {
                VStack(spacing: 8) {
                    ProgressView()
                    Text(mapper.opening ? L10n.mapOpening : L10n.mapMeasuring(items: mapper.entries.formatted(), size: fmt(0)))
                        .font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
            }
            Text(L10n.mapReadOnlyNote).font(.caption2).foregroundStyle(.secondary)
        }
        .onAppear {
            mapper.appear()
            relayout()
        }
        .onChange(of: layoutKey) { _, _ in relayout() }
        .onChange(of: mapper.scope) { _, _ in
            focus = nil
            selected = nil
            hovered = nil
        }
    }

    // MARK: desenho

    /// Muda quando a árvore, a pasta do centro ou a lista da limpeza mudam.
    private var layoutKey: String {
        "\(mapper.revision)|\(focus ?? "")|\(targets.count)|\(targets.reduce(Int64(0)) { $0 + $1.bytes })"
    }

    /// Recalcula fatias e cores só quando muda algo (passar o mouse não recalcula).
    private func relayout() {
        known = MapKnowledge(targets)
        guard let root = mapper.root else { segments = []; colors = [:]; return }
        if let f = focus, root.find(f) == nil { focus = nil }
        let center = root.find(focus ?? root.path) ?? root
        segments = Sunburst.segments(center)
        var c: [String: Color] = [:]
        for s in segments {
            c[s.id] = MapPalette.color(for: s, node: s.kind == .node ? center.find(s.path) : nil, known: known)
        }
        colors = c
    }

    private var header: some View {
        HStack(spacing: 8) {
            Picker("", selection: Binding(get: { mapper.scope }, set: { s in
                mapper.setScope(s)
                Analytics.mapAction("scope", scope: s)
            })) {
                Text(L10n.mapScopeHome).tag(DiskMapPlan.Scope.home)
                Text(L10n.mapScopeDisk).tag(DiskMapPlan.Scope.disk)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            if mapper.measuring {
                ProgressView().controlSize(.small)
                // Com um mapa anterior na tela, ele fica até o novo terminar.
                Text(mapper.measuredAt != nil
                     ? L10n.mapUpdating(items: mapper.entries.formatted())
                     : L10n.mapMeasuring(items: mapper.entries.formatted(), size: fmt(mapper.root?.bytes ?? 0)))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button(L10n.mapStop) { mapper.cancel() }.controlSize(.small)
            } else {
                if let at = mapper.measuredAt {
                    // Atualiza sozinho: o app fica aberto por dias.
                    TimelineView(.periodic(from: .now, by: 30)) { ctx in
                        Text(ctx.date.timeIntervalSince(at) < 60 ? L10n.mapMeasuredJustNow
                                                                 : L10n.mapMeasuredAgo(relativeAge(at)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !mapper.refining.isEmpty {
                    ProgressView().controlSize(.mini)
                    Text(L10n.mapRefining).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    focus = nil
                    selected = nil
                    mapper.measure()
                    Analytics.mapAction("remeasure", scope: mapper.scope)
                } label: { Label(L10n.mapRemeasure, systemImage: "arrow.clockwise") }
                .controlSize(.small)
            }
        }
    }

    private func breadcrumb(_ root: MapNode, _ center: MapNode) -> some View {
        var trail: [MapNode] = [root]
        var cur = root
        while cur.path != center.path,
              let next = cur.children.first(where: { $0.isDirectory && (center.path == $0.path || center.path.hasPrefix($0.path + "/")) }) {
            trail.append(next)
            cur = next
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(Array(trail.enumerated()), id: \.element.path) { i, n in
                    if i > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                    Button(displayName(n)) { go(to: n.path == root.path ? nil : n.path) }
                        .buttonStyle(.plain)
                        .font(.caption.weight(i == trail.count - 1 ? .semibold : .regular))
                        .foregroundStyle(i == trail.count - 1 ? Color.primary : Color.accentColor)
                }
            }
        }
    }

    private func chart(_ center: MapNode) -> some View {
        let size = CGSize(width: chartSide, height: chartSide)
        let hoverID: String? = { if case .segment(let s)? = hovered { return s.id }; return nil }()
        let rowPath: String? = { if case .row(let p)? = hovered { return p }; return nil }()
        return ZStack {
            Canvas { ctx, sz in
                let edge = Color(nsColor: .windowBackgroundColor)
                for s in segments {
                    let p = Sunburst.path(s, in: sz)
                    ctx.fill(p, with: .color(colors[s.id] ?? .gray))
                    ctx.stroke(p, with: .color(edge), lineWidth: 0.8)
                }
                for s in segments where s.id == hoverID || (s.kind == .node && s.path == rowPath) {
                    ctx.stroke(Sunburst.path(s, in: sz), with: .color(.primary), lineWidth: 2)
                }
            }
            VStack(spacing: 2) {
                if focus != nil {
                    Image(systemName: "chevron.up").font(.caption2).foregroundStyle(.secondary)
                }
                Text(displayName(center)).font(.caption.weight(.semibold)).lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(centerSize(center)).font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(width: Sunburst.radii(size).center * 1.8)
            .allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Circle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let p):
                switch Sunburst.hit(p, in: size, segments: segments) {
                case .segment(let s)?: hovered = .segment(s)
                case .center?: hovered = .center
                case nil: hovered = nil
                }
            case .ended: hovered = nil
            }
        }
        .gesture(SpatialTapGesture().onEnded { tap in
            switch Sunburst.hit(tap.location, in: size, segments: segments) {
            case .center?: goUp(center)
            case .segment(let s)? where s.kind == .node:
                if let n = center.find(s.path), n.isDirectory, n.status == .measured {
                    go(to: n.path)
                } else {
                    select(s.path, in: center)
                }
            default: break
            }
        })
        .help(focus != nil ? L10n.mapUp : "")
    }

    /// O item em destaque: o do mouse, senão o clicado, senão a pasta do centro.
    private func detail(_ root: MapNode, _ center: MapNode) -> some View {
        var node: MapNode = center
        var other: MapSegment?
        switch hovered {
        case .segment(let s)?:
            if s.kind == .other { other = s } else if let n = center.find(s.path) { node = n }
        case .row(let p)?: if let n = center.find(p) { node = n }
        default: if let sel = selected, let n = center.find(sel) { node = n }
        }
        return VStack(alignment: .leading, spacing: 3) {
            if let other {
                Text(L10n.mapSmaller(count: other.count, size: fmt(other.bytes)))
                    .font(.callout.weight(.semibold))
                Text(tilde(other.path)).font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(displayName(node)).font(.callout.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Text(fmt(node.bytes)).font(.callout).foregroundStyle(.secondary)
                    if node.path != center.path && center.bytes > 0 {
                        Text(L10n.mapShareOf(pct: percent(node.bytes, of: center.bytes), name: displayName(center)))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                knowledgeView(node).font(.caption).foregroundStyle(.secondary)
                if !node.isVolumeSlice { HStack(spacing: 10) {
                    Text(tilde(node.path)).font(.caption2).foregroundStyle(.tertiary)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Button(L10n.revealInFinder) { reveal(node.path) }
                        .buttonStyle(.link).font(.caption)
                    if let q = cleanerQuery(node) {
                        Button(L10n.mapShowInCleaner) {
                            showInCleaner(q)
                            Analytics.mapAction("cleaner", scope: mapper.scope)
                        }
                        .buttonStyle(.link).font(.caption)
                    }
                } }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
    }

    private var legend: some View {
        // Seis itens no disco inteiro não cabem numa linha: quebra entre eles
        // em vez de cortar o primeiro ("Seguro de li…", visto em 2026-12-17).
        WrapLayout(spacing: 8) {
            legendDot(MapPalette.color(MapPalette.rgb(.safe)), L10n.mapLegendSafe)
            legendDot(MapPalette.color(MapPalette.rgb(.caution)), L10n.mapLegendCaution)
            legendDot(MapPalette.color(MapPalette.rgb(.info)), L10n.mapLegendInfo)
            legendDot(MapPalette.color(MapPalette.neutral), L10n.mapLegendYours)
            if mapper.scope == .disk {
                legendDot(MapPalette.color(MapPalette.system), L10n.mapLegendSystem)
                legendDot(MapPalette.color(MapPalette.neutral, opacity: MapPalette.unreadOpacity * 2),
                          L10n.mapLegendUnread)
            }
        }
        .font(.caption2).foregroundStyle(.secondary)
    }

    private func legendDot(_ c: Color, _ text: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 8, height: 8); Text(text).lineLimit(1) }
            .fixedSize()
    }

    /// Os maiores itens da pasta do centro, com o mesmo destaque do gráfico.
    private func childrenList(_ center: MapNode) -> some View {
        let kids = Array(center.children.filter { $0.bytes > 0 }.prefix(listRows))
        return ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(kids) { n in
                    let seg = segments.first { $0.kind == .node && $0.path == n.path }
                    HStack(spacing: 6) {
                        Circle().fill(seg.flatMap { colors[$0.id] } ?? MapPalette.color(MapPalette.neutral))
                            .frame(width: 8, height: 8)
                        Image(systemName: icon(n)).font(.caption).foregroundStyle(.secondary)
                        Text(displayName(n)).font(.callout).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(fmt(n.bytes)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        Button { reveal(n.path) } label: { Image(systemName: "magnifyingglass") }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .help(L10n.revealInFinder)
                            .opacity(n.isVolumeSlice ? 0 : 1)
                            .disabled(n.isVolumeSlice)
                    }
                    .padding(.vertical, 2).padding(.horizontal, 4)
                    .background(hovered == .row(n.path) ? Color.gray.opacity(0.15) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside { hovered = .row(n.path) } else if hovered == .row(n.path) { hovered = nil }
                    }
                    .onTapGesture {
                        if n.isDirectory && n.status == .measured { go(to: n.path) } else { select(n.path, in: center) }
                    }
                }
                let listed = kids.reduce(Int64(0)) { $0 + $1.bytes }
                if center.bytes > listed {
                    let count = center.otherCount + center.children.count - kids.count
                    Text(L10n.mapSmaller(count: count, size: fmt(center.bytes - listed)))
                        .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
                }
            }
        }
        .frame(height: wide ? nil : 170)
        .frame(maxHeight: wide ? .infinity : nil)
    }

    /// Pastas que ficaram fora da conta, uma linha por motivo.
    @ViewBuilder
    private func notMeasured(_ root: MapNode) -> some View {
        let skipped = root.skipped()
        let groups: [(MapSkip, [MapNode])] = [MapSkip.cloud, .otherApps, .stalled].compactMap { why in
            let ns = skipped.filter { $0.status == .skipped(why) }
            return ns.isEmpty ? nil : (why, ns)
        }
        let unreadable = mapper.measuring ? 0 : mapper.tally.unreadable
        // A conta que o CLI imprime: se não fechar, o total não é confiável.
        let countBroken = !mapper.measuring && mapper.measuredAt != nil && !mapper.tally.countCloses
        if !groups.isEmpty || unreadable > 0 || countBroken {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.mapNotMeasured).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(groups, id: \.0) { why, nodes in
                    // Botão embaixo do texto: ao lado, apertava a frase no meio.
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(nodes.map(\.name).joined(separator: ", ")) — \(skipReason(nodes[0]))")
                            .font(.caption2).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if why == .otherApps {
                            Button(L10n.mapOpenSettings) {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .buttonStyle(.link).font(.caption2)
                        }
                    }
                }
                if unreadable > 0 {
                    Text(L10n.mapUnreadable(unreadable)).font(.caption2).foregroundStyle(.secondary)
                }
                if countBroken {
                    Text(L10n.mapCountBroken).font(.caption2).foregroundStyle(.orange)
                }
            }
        }
        if !mapper.measuring && mapper.tally.cloneSharedBytes >= Self.clonesNoteFloor {
            Text(L10n.mapClonesNote(fmt(mapper.tally.cloneSharedBytes)))
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Abaixo disso a nota dos clones é ruído (um app copiado aqui e ali).
    static let clonesNoteFloor: Int64 = 1_000_000_000

    // MARK: ações

    private func go(to path: String?) {
        focus = path
        selected = nil
        hovered = nil
        if let path, let root = mapper.root, let n = root.find(path) {
            mapper.refine(n)
            Analytics.mapAction("drill", scope: mapper.scope, depth: depth(of: path, in: root))
        }
    }

    /// Item que não abre (arquivo ou fatia de volume): fica em destaque no detalhe.
    private func select(_ path: String, in center: MapNode) {
        selected = path
        guard let n = center.find(path), n.isVolumeSlice else { return }
        let type: String
        switch n.kind {
        case .systemVolume: type = "system"
        case .swapVolume: type = "swap"
        case .otherVolumes: type = "volumes"
        default: type = "unread"
        }
        Analytics.mapAction("slice", scope: mapper.scope, type: type)
    }

    /// Quantos níveis abaixo da raiz está a pasta (1 = filho direto).
    private func depth(of path: String, in root: MapNode) -> Int {
        var cur = root
        var d = 0
        while cur.path != path,
              let next = cur.children.first(where: { $0.isDirectory && (path == $0.path || path.hasPrefix($0.path + "/")) }) {
            cur = next
            d += 1
        }
        return d
    }

    private func goUp(_ center: MapNode) {
        guard let root = mapper.root, center.path != root.path else { return }
        let parent = (center.path as NSString).deletingLastPathComponent
        go(to: root.find(parent) == nil || parent == root.path ? nil : parent)
    }

    private func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        Analytics.mapAction("finder", scope: mapper.scope)
    }

    // MARK: textos

    private func displayName(_ n: MapNode) -> String {
        switch n.kind {
        case .systemTemp: return L10n.mapSystemTemp
        case .sharedTemp: return L10n.mapSharedTemp
        case .systemVolume: return L10n.mapSystemVolume
        case .swapVolume: return L10n.mapSwapVolume
        case .otherVolumes: return L10n.mapOtherVolumes
        case .unmeasured: return L10n.mapUnmeasuredSlice
        case .folder, .file: return n.name
        }
    }

    private func icon(_ n: MapNode) -> String {
        switch n.kind {
        case .systemVolume, .swapVolume, .otherVolumes: return "internaldrive"
        case .unmeasured: return "questionmark.folder"
        case .file: return "doc"
        default: return "folder"
        }
    }

    /// Tamanho no centro; na raiz do disco inteiro, quanto do disco está usado.
    private func centerSize(_ center: MapNode) -> String {
        guard mapper.scope == .disk, center.path == mapper.root?.path,
              let total = mapper.volumes?.containerTotal, total > 0 else { return fmt(center.bytes) }
        return L10n.mapUsedOf(used: fmt(center.bytes), total: fmt(total))
    }

    private func tilde(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    private func percent(_ part: Int64, of total: Int64) -> String {
        let p = Double(part) / Double(total) * 100
        return p < 1 ? "<1%" : "\(Int(p.rounded()))%"
    }

    /// O que a limpeza sabe do item: o tier dele, ou quanto de cada tier há
    /// dentro da pasta e quanto sobra de arquivo do usuário. ("A limpeza conhece
    /// X aqui dentro" não dizia o que dava para limpar.) Cada parte é um bloco
    /// que não se parte: o texto corrido quebrava entre "405,98 GB" e "são seus
    /// arquivos" (visto em 2026-12-17).
    @ViewBuilder
    private func knowledgeView(_ n: MapNode) -> some View {
        let parts = knowledgeParts(n)
        if parts.isEmpty {
            Text(knowledgeSentence(n)).fixedSize(horizontal: false, vertical: true)
        } else {
            WrapLayout(spacing: 6) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    HStack(spacing: 3) {
                        if let c = p.color { Circle().fill(c).frame(width: 7, height: 7) }
                        Text(p.text).lineLimit(1)
                    }
                    .fixedSize()
                }
            }
        }
    }

    /// Frase única: o tier do item, a explicação de uma fatia de volume, o motivo
    /// de ter ficado de fora ou "seus arquivos".
    private func knowledgeSentence(_ n: MapNode) -> String {
        switch n.kind {
        case .systemVolume: return L10n.mapSystemVolumeDetail
        case .swapVolume: return L10n.mapSwapDetail
        case .otherVolumes: return L10n.mapOtherVolumesDetail
        case .unmeasured: return L10n.mapUnmeasuredDetail
        default: break
        }
        if let owner = known.owner(of: n.path) {
            let tier: String
            switch owner.tier {
            case .safe: tier = L10n.tierSafe
            case .caution: tier = L10n.tierCaution
            case .info: tier = L10n.tierInfo
            case .watched: tier = L10n.tierWatched
            }
            return "\(tier) · \(owner.target.displayLabel)"
        }
        if case .skipped = n.status { return skipReason(n) }
        return L10n.mapYoursDetail
    }

    /// Partes da pasta por tipo, cada uma com a cor da legenda. Vazio quando o
    /// item tem uma frase só (é da limpeza, é volume, ou não há nada conhecido).
    /// No disco inteiro, sistema e o que não deu para ler saem do "seus
    /// arquivos": antes a raiz dizia que 406 GB eram seus, contando o macOS.
    private func knowledgeParts(_ n: MapNode) -> [(color: Color?, text: String)] {
        guard !n.isVolumeSlice, n.status == .measured, known.owner(of: n.path) == nil else { return [] }
        var parts: [(color: Color?, text: String)] = []
        var counted: Int64 = 0
        let inside = known.inside(n.path)
        for (tier, short) in [(Tier.safe, L10n.mapShortSafe), (.caution, L10n.mapShortCaution),
                              (.info, L10n.mapShortInfo)] {
            guard let b = inside[tier], b > 0 else { continue }
            counted += b
            parts.append((MapPalette.color(MapPalette.rgb(tier)), "\(fmt(b)) \(short)"))
        }
        let slices = n.children.filter(\.isVolumeSlice)
        let system = slices.filter { $0.kind != .unmeasured }.reduce(Int64(0)) { $0 + $1.bytes }
        let unread = slices.filter { $0.kind == .unmeasured }.reduce(Int64(0)) { $0 + $1.bytes }
        if system > 0 {
            counted += system
            parts.append((MapPalette.color(MapPalette.system), "\(fmt(system)) \(L10n.mapShortSystem)"))
        }
        if unread > 0 {
            counted += unread
            parts.append((MapPalette.color(MapPalette.neutral, opacity: MapPalette.unreadOpacity * 2),
                          "\(fmt(unread)) \(L10n.mapShortUnread)"))
        }
        guard !parts.isEmpty else { return [] }
        let rest = n.bytes - counted
        if rest > 0 { parts.append((nil, L10n.mapRestYours(fmt(rest)))) }
        return parts
    }

    private func skipReason(_ n: MapNode) -> String {
        guard case .skipped(let why) = n.status else { return "" }
        switch why {
        case .cloud: return L10n.mapSkipCloud
        case .otherApps: return L10n.mapSkipOtherApps
        case .stalled: return L10n.mapSkipStalled
        }
    }

    /// Texto para a busca da limpeza: o caminho do item conhecido, ou o desta
    /// pasta quando há itens conhecidos dentro dela (a busca casa com o caminho).
    private func cleanerQuery(_ n: MapNode) -> String? {
        guard !n.isVolumeSlice else { return nil }
        if let owner = known.owner(of: n.path) { return owner.target.url.path }
        return known.inside(n.path).isEmpty ? nil : n.path + "/"
    }
}
