import AppKit
import SwiftUI
import PulseCore

/// Tela de Processamento da janela: faixa de resumo, mapa de calor dos núcleos e a árvore de apps/processos.
/// Coleta só enquanto aberta: núcleos a cada 1 s (modo rápido do motor) e processos a cada 2 s.
struct ProcessesView: View {
    @Environment(MetricsStore.self) private var store
    @Environment(\.engine) private var engine
    @State private var table = ProcessTable()

    static let layout = CPUTopology.layout()
    private static let chip = Sysctl.string("machdep.cpu.brand_string") ?? "Processador"

    /// Dev: abre direto na lista de processos (captura de tela).
    static var demoOpenList = false
    /// Subpágina com a árvore de apps e processos.
    @State private var showingList = ProcessesView.demoOpenList

    var body: some View {
        Group {
            if showingList { list } else { overview }
        }
        .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 20)
        .onAppear { engine?.demand.set("processes", metrics: [.cpu, .sensors], fast: true) }
        .onDisappear { engine?.demand.remove("processes") }
        .onChange(of: store.cpu?.cores, initial: true) { _, cores in if let cores { table.record(cores: cores) } }
        .task { await table.run() }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Processamento").font(.system(size: 22, weight: .bold))
                    Text(chipText).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
                }
                SummaryStrip(table: table)
                CoreHeatmap(history: table.coreHistory, current: store.cpu?.cores ?? [])
                TopApps(table: table) { showingList = true }
            }
        }
        .scrollIndicators(.never)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Button { showingList = false } label: {
                    Label("Processamento", systemImage: "chevron.left").font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain).foregroundStyle(DiskStyle.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Apps e processos").font(.system(size: 22, weight: .bold))
                    Text(table.processes.map { "\($0.count) processos em \(table.appCount) apps" } ?? "Medindo…")
                        .font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
                }
            }
            ProcessTree(table: table)
        }
    }

    private var chipText: String {
        let total = Self.layout.reduce(0) { $0 + $1.cores.count }
        return "\(Self.chip) · \(total) núcleos (" + Self.layout.map { "\($0.cores.count) \($0.name)" }.joined(separator: " + ") + ")"
    }

    /// Cor por tipo de núcleo: os mais rápidos em violeta, os de desempenho em azul, os econômicos em verde.
    static func color(for cluster: String) -> Color {
        switch cluster.lowercased() {
        case let n where n.contains("super"): Palette.rgb(0xBF5AF2)
        case let n where n.contains("effic"): Palette.rgb(0x30D158)
        default: Palette.rgb(0x64D2FF)
        }
    }
}

// MARK: Faixa de resumo

private struct SummaryStrip: View {
    var table: ProcessTable
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs

    var body: some View {
        let cpu = store.cpu, sensors = store.sensors
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("CPU").font(.system(size: 11, weight: .semibold)).foregroundStyle(DiskStyle.tertiary)
                Text(cpu.map { Format.percent($0.total) } ?? "–")
                    .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
            }
            .frame(width: 86, alignment: .leading)
            UsageHistory(values: store.history(.cpu).values, color: Palette.rgb(0x64D2FF))
                .frame(height: 46).frame(maxWidth: .infinity)
            Divider().frame(height: 46).overlay(Color.white.opacity(0.1))
            stat("Temperatura", sensors?.groups[.cpu].map {
                Format.temperature($0.average, unit: prefs.temperatureUnit) + " · máx. " + Format.temperature($0.maximum, unit: prefs.temperatureUnit)
            } ?? "–")
            if let fans = sensors.flatMap({ MetricSummary.fanSummary($0.fans) }) {
                stat("Ventoinhas", fans.replacingOccurrences(of: " · ", with: " e "))
            }
            stat("Processos", table.processes.map { "\($0.count) em \(table.appCount) apps" } ?? "–")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .glassCard(radius: 14)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(DiskStyle.tertiary)
            Text(value).font(.system(size: 13, weight: .medium)).monospacedDigit().lineLimit(1)
        }
        .fixedSize()
    }
}

// MARK: Quem mais usa

/// Os 5 apps que mais usam CPU agora e o link para a lista completa.
private struct TopApps: View {
    var table: ProcessTable
    var openList: () -> Void
    private static let cores = Double(max(ProcessInfo.processInfo.activeProcessorCount, 1))

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Quem mais usa a CPU agora").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("% de um núcleo, como no Monitor de Atividade").font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary)
            }
            if table.processes == nil {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Medindo os apps…").font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12)
            } else {
                let top = table.topByCPU
                let peak = max(top.first?.cpu ?? 0, 0.0001)
                VStack(spacing: 6) {
                    ForEach(top) { row in
                        HStack(spacing: 10) {
                            Group {
                                if let icon = table.icon(for: row) { Image(nsImage: icon).resizable() }
                                else { Image(systemName: "gearshape.fill").resizable().scaledToFit().padding(2).foregroundStyle(DiskStyle.tertiary) }
                            }
                            .frame(width: 18, height: 18)
                            Text(row.name).font(.system(size: 13)).lineLimit(1).frame(width: 200, alignment: .leading)
                            Capsule().fill(Color.white.opacity(0.07)).frame(height: 6)
                                .overlay(alignment: .leading) {
                                    GeometryReader { g in
                                        Capsule().fill(Palette.rgb(0x64D2FF)).frame(width: max(g.size.width * row.cpu / peak, 3))
                                    }
                                }
                            Text(Self.percent(row.cpu * Self.cores * 100)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                .frame(width: 56, alignment: .trailing)
                            Text(Format.bytes(Int64(row.memory))).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary).monospacedDigit()
                                .frame(width: 80, alignment: .trailing)
                        }
                    }
                }
            }
            Divider().overlay(Color.white.opacity(0.08))
            Button(action: openList) {
                HStack(spacing: 4) {
                    Text("Ver todos os apps e processos")
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                }
                .font(.system(size: 12, weight: .medium))
                .contentShape(.rect)
            }
            .buttonStyle(.plain).foregroundStyle(Palette.rgb(0x64D2FF))
        }
        .padding(16)
        .glassCard(radius: 14)
    }

    private static func percent(_ p: Double) -> String {
        p < 10 ? p.formatted(.number.precision(.fractionLength(1))) + "%" : "\(Int(p.rounded()))%"
    }
}

// MARK: Mapa de calor

/// Uma linha por núcleo, uma coluna por segundo (último minuto); a cor mais forte é mais uso.
private struct CoreHeatmap: View {
    var history: [RingBuffer]
    var current: [Double]

    private static let rowHeight: CGFloat = 10
    private static let rowGap: CGFloat = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Núcleos").font(.system(size: 13, weight: .semibold))
                Text("último minuto, um quadro por segundo").font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary)
                Spacer()
                legend
            }
            ForEach(ProcessesView.layout, id: \.name) { cluster in
                group(cluster)
            }
            HStack {
                Text("60 s atrás")
                Spacer()
                Text("agora")
            }
            .font(.system(size: 10)).foregroundStyle(DiskStyle.tertiary)
            .padding(.leading, 134).padding(.trailing, 52)
        }
        .padding(16)
        .glassCard(radius: 14)
    }

    private func group(_ cluster: CPUClusterLayout) -> some View {
        let color = ProcessesView.color(for: cluster.name)
        let values = cluster.cores.map { current.indices.contains($0) ? current[$0] : 0 }
        let average = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(cluster.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(color).lineLimit(1)
                Text("média \(Format.percent(average))").font(.system(size: 10)).foregroundStyle(DiskStyle.tertiary).monospacedDigit()
            }
            .frame(width: 84, alignment: .leading)
            VStack(alignment: .trailing, spacing: Self.rowGap) {
                ForEach(cluster.cores, id: \.self) { core in
                    Text("#\(core)").frame(height: Self.rowHeight)
                }
            }
            .font(.system(size: 9, weight: .medium)).foregroundStyle(DiskStyle.tertiary).monospacedDigit()
            .frame(width: 26, alignment: .trailing)
            Canvas { ctx, size in
                let columns = ProcessTable.historyLength
                let cell = size.width / CGFloat(columns)
                for (row, core) in cluster.cores.enumerated() {
                    let y = CGFloat(row) * (Self.rowHeight + Self.rowGap)
                    let values = history.indices.contains(core) ? history[core].values : []
                    let offset = columns - values.count
                    for column in 0..<columns {
                        let rect = CGRect(x: CGFloat(column) * cell, y: y, width: max(cell - 1, 1), height: Self.rowHeight)
                        let usage = column >= offset ? values[column - offset] : -1
                        let shading: GraphicsContext.Shading = usage < 0
                            ? .color(.white.opacity(0.03))
                            : .color(color.opacity(0.07 + 0.93 * pow(min(max(usage, 0), 1), 0.6)))
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: shading)
                    }
                }
            }
            .frame(height: CGFloat(cluster.cores.count) * (Self.rowHeight + Self.rowGap) - Self.rowGap)
            VStack(alignment: .trailing, spacing: Self.rowGap) {
                ForEach(cluster.cores, id: \.self) { core in
                    Text(current.indices.contains(core) ? Format.percent(current[core]) : "–").frame(height: Self.rowHeight)
                }
            }
            .font(.system(size: 10, weight: .semibold)).monospacedDigit()
            .frame(width: 44, alignment: .trailing)
        }
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("0%")
            HStack(spacing: 1) {
                ForEach([0.0, 0.15, 0.35, 0.6, 1.0], id: \.self) { u in
                    RoundedRectangle(cornerRadius: 1.5).fill(Palette.rgb(0x64D2FF).opacity(0.07 + 0.93 * pow(u, 0.6)))
                        .frame(width: 10, height: 10)
                }
            }
            Text("100%")
        }
        .font(.system(size: 10)).foregroundStyle(DiskStyle.tertiary)
    }
}

/// Área do histórico em escala fixa (0 a 1), desenhada num Canvas só.
struct UsageHistory: View {
    var values: [Double]
    var color: Color

    var body: some View {
        Canvas { ctx, size in
            let step = size.width / CGFloat(max(ProcessTable.historyLength - 1, 1))
            let start = size.width - step * CGFloat(max(values.count - 1, 0))
            func point(_ i: Int) -> CGPoint {
                CGPoint(x: start + CGFloat(i) * step, y: size.height * (1 - CGFloat(min(max(values[i], 0), 1))))
            }
            guard values.count > 1 else { return }
            var line = Path()
            line.move(to: point(0))
            for i in values.indices.dropFirst() { line.addLine(to: point(i)) }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: start, y: size.height))
            area.closeSubpath()
            ctx.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.4), color.opacity(0.03)]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(color), lineWidth: 1.5)
        }
    }
}

// MARK: Árvore de processos

private struct ProcessTree: View {
    @Bindable var table: ProcessTable
    @Environment(AppActions.self) private var actions
    /// App com as ações de sair abertas; `force` = pedindo confirmação.
    @State private var acting: (id: String, force: Bool)?

    private static let cores = Double(max(ProcessInfo.processInfo.activeProcessorCount, 1))
    private static let widths: (cpu: CGFloat, memory: CGFloat, gpu: CGFloat, disk: CGFloat, actions: CGFloat) = (110, 90, 64, 120, 132)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Clique num app para ver os processos dele").font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(DiskStyle.tertiary)
                    TextField("Buscar app ou processo", text: $table.query).textFieldStyle(.plain)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(Color.white.opacity(0.07), in: .rect(cornerRadius: 7))
                .frame(width: 230)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
            header
            Divider().overlay(Color.white.opacity(0.08))
            if table.processes == nil {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Medindo os processos…").font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if table.rows.isEmpty {
                Text("Nada encontrado para “\(table.query)”").font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(table.rows) { row in
                            line(row, child: false)
                            if table.expanded.contains(row.id) {
                                ForEach(row.children) { line($0, child: true) }
                            }
                        }
                    }
                }
                .scrollIndicators(.automatic)
            }
            Divider().overlay(Color.white.opacity(0.08))
            footer.padding(.horizontal, 14).padding(.vertical, 8)
        }
        .frame(maxHeight: .infinity)
        .glassCard(radius: 14)
    }

    private var header: some View {
        HStack(spacing: 0) {
            column("Nome", .name).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 20)
            column("CPU", .cpu).frame(width: Self.widths.cpu, alignment: .trailing)
                .help("Em % de um núcleo, como no Monitor de Atividade: 200% = dois núcleos inteiros")
            column("Memória", .memory).frame(width: Self.widths.memory, alignment: .trailing)
            column("GPU", .gpu).frame(width: Self.widths.gpu, alignment: .trailing)
            column("Disco", .disk).frame(width: Self.widths.disk, alignment: .trailing)
            Spacer().frame(width: Self.widths.actions, height: 1)
        }
        .padding(.horizontal, 14).padding(.bottom, 6)
    }

    private func column(_ title: String, _ key: ProcessTable.Column) -> some View {
        Button { table.sort = key } label: {
            HStack(spacing: 3) {
                Text(title)
                if table.sort == key { Image(systemName: key == .name ? "chevron.up" : "chevron.down").font(.system(size: 7, weight: .bold)) }
            }
            .font(.system(size: 11, weight: table.sort == key ? .semibold : .medium))
            .foregroundStyle(table.sort == key ? Color.white : DiskStyle.tertiary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func line(_ row: ProcessTable.Row, child: Bool) -> some View {
        let running = child ? nil : table.runningApp(for: row)
        let isOpen = table.expanded.contains(row.id)
        return HStack(spacing: 0) {
            HStack(spacing: 7) {
                Group {
                    if !row.children.isEmpty {
                        Button { table.toggle(row) } label: {
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                                .rotationEffect(.degrees(isOpen ? 90 : 0)).frame(width: 14, height: 18).contentShape(.rect)
                        }
                        .buttonStyle(.plain).foregroundStyle(DiskStyle.secondary)
                    } else {
                        Spacer().frame(width: 14, height: 1)
                    }
                }
                .padding(.leading, child ? 20 : 0)
                icon(row, size: child ? 14 : 18)
                Text(row.name).font(.system(size: child ? 12 : 13)).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(child ? DiskStyle.secondary : Color.white)
                Text(row.detail).font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary).lineLimit(1).truncationMode(.middle)
                    .layoutPriority(-1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            cpuCell(row.cpu).frame(width: Self.widths.cpu, alignment: .trailing)
            Text(Format.bytes(Int64(row.memory))).frame(width: Self.widths.memory, alignment: .trailing)
            Text(row.gpu >= 0.001 ? Self.percent(row.gpu * 100) : "–").frame(width: Self.widths.gpu, alignment: .trailing)
            Text(row.disk >= 1_000 ? "↓\(Format.rate(row.diskRead)) ↑\(Format.rate(row.diskWrite))" : "–")
                .frame(width: Self.widths.disk, alignment: .trailing)
            actionsCell(row, running).frame(width: Self.widths.actions, alignment: .trailing)
        }
        .font(.system(size: 12)).monospacedDigit()
        .padding(.horizontal, 14).frame(height: child ? 24 : 30)
        .background(acting?.id == row.id ? Color.white.opacity(0.06) : child ? Color.white.opacity(0.02) : .clear)
        .contentShape(.rect)
        .onTapGesture { if !row.children.isEmpty { table.toggle(row) } }
    }

    @ViewBuilder private func icon(_ row: ProcessTable.Row, size: CGFloat) -> some View {
        if let icon = table.icon(for: row) {
            Image(nsImage: icon).resizable().frame(width: size, height: size)
        } else {
            Image(systemName: "gearshape.fill").resizable().scaledToFit().frame(width: size - 4, height: size - 4)
                .frame(width: size, height: size).foregroundStyle(DiskStyle.tertiary)
        }
    }

    /// % de um núcleo, com uma barra fina na escala da máquina inteira.
    private func cpuCell(_ fraction: Double) -> some View {
        let perCore = fraction * Self.cores * 100
        return HStack(spacing: 8) {
            Capsule().fill(Color.white.opacity(0.08)).frame(width: 36, height: 4)
                .overlay(alignment: .leading) {
                    Capsule().fill(Palette.rgb(0x64D2FF)).frame(width: max(36 * min(fraction * 4, 1), fraction > 0.0005 ? 2 : 0), height: 4)
                }
            Text(Self.percent(perCore)).fontWeight(perCore >= 50 ? .semibold : .regular)
        }
    }

    private static func percent(_ p: Double) -> String {
        p < 10 ? p.formatted(.number.precision(.fractionLength(1))) + "%" : "\(Int(p.rounded()))%"
    }

    /// Sempre um HStack: vazio, um `EmptyView` com `.frame` some e desalinha as colunas.
    private func actionsCell(_ row: ProcessTable.Row, _ running: NSRunningApplication?) -> some View {
        HStack(spacing: 6) { actions(row, running) }
    }

    @ViewBuilder private func actions(_ row: ProcessTable.Row, _ running: NSRunningApplication?) -> some View {
        if let running, acting?.id == row.id {
            HStack(spacing: 6) {
                if acting?.force == true {
                    SecondaryButton(title: "Não") { acting = nil }
                    ToolButton(title: "Forçar", role: .destructive) { running.forceTerminate(); acting = nil }
                } else {
                    SecondaryButton(title: "Forçar…") { acting?.force = true }
                    ToolButton(title: "Sair") { running.terminate(); acting = nil }
                }
            }
        } else if running != nil {
            Button { acting = (row.id, false) } label: {
                Image(systemName: "xmark.circle").font(.system(size: 13)).foregroundStyle(DiskStyle.tertiary)
            }
            .buttonStyle(.plain).help("Sair do \(row.name)")
        }
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(footerText).font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary).lineLimit(1)
            Spacer()
            Button { actions.openActivityMonitor() } label: {
                Label("Monitor de Atividade", systemImage: "arrow.up.forward.app").font(.system(size: 11))
            }
            .buttonStyle(.plain).foregroundStyle(DiskStyle.secondary)
        }
    }

    private var footerText: String {
        let shown = min(table.matchingCount, ProcessTable.rowLimit)
        let count = table.matchingCount > shown ? "Mostrando \(shown) de \(table.matchingCount) apps. " : ""
        return count + "Processos do sistema só mostram a GPU: o macOS exige admin para o resto."
    }
}
