import SwiftUI
import PulseCore

/// Painel do menu: desenhado em SwiftUI sobre o fundo nativo do NSMenu.
struct MenuPanel: View {
    static let width: CGFloat = 360
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    @Environment(PanelRouter.self) private var router
    /// Altura do painel geral: o detalhamento ocupa o mesmo espaço, então o menu não muda de tamanho.
    @State private var overviewHeight: CGFloat = 0

    var body: some View {
        Group {
            if let route = router.route {
                Group {
                    switch route {
                    case .process(let detail): ProcessDetailView(detail: detail)
                    }
                }
                .frame(height: overviewHeight > 0 ? overviewHeight : 560)
            } else {
                overview.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { overviewHeight = $0 }
            }
        }
        .frame(width: Self.width)
    }

    private var overview: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                ring(.cpu, store.cpu?.total, .blue, chevron: true).opensDetail(.cpu)
                ring(.gpu, store.gpu?.utilization, .purple, chevron: true).opensDetail(.gpu)
                ring(.memory, store.memory?.fraction, .teal, chevron: true).opensDetail(.memory)
                ring(.sensors, store.sensors?.headline.map { ($0 - 20) / 80 }, .green)
            }
            ProcessorModule()
            MemoryModule()
            HStack(alignment: .top, spacing: 10) {
                TemperatureModule()
                if SystemInfo.hasBattery { BatteryModule() }
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 10) {
                NetworkModule()
                DiskModule()
            }
            .fixedSize(horizontal: false, vertical: true)
            ToolsModule()
        }
        .padding(12)
    }

    private func ring(_ metric: Metric, _ fraction: Double?, _ color: Color, chevron: Bool = false) -> some View {
        let level = MetricSummary.level(for: metric, in: store)
        return Ring(fraction: fraction ?? 0, color: level.color(default: color),
                    value: MetricSummary.value(for: metric, in: store, unit: prefs.temperatureUnit),
                    label: metric == .sensors ? "Temp." : metric.title, chevron: chevron)
            // Respiro para o fundo do hover não encostar no anel nem no rótulo.
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
    }
}

// MARK: Módulos

struct ProcessorModule: View {
    /// Mesmas linhas antes dos dados chegarem, para a altura do painel não mudar.
    static let placeholder = CPUTopology.layout().map { CPUReading.Cluster(name: $0.name, usage: 0) }
    @Environment(MetricsStore.self) private var store
    var body: some View {
        Module(title: "Processador", symbol: "cpu", trailing: store.cpu.map { Format.percent($0.total) }, detail: .cpu) {
            Sparkline(values: store.history(.cpu).values, color: .blue).frame(height: 34)
            ForEach(store.cpu?.clusters ?? Self.placeholder, id: \.name) { cluster in
                BarRow(label: cluster.name, value: Format.percent(cluster.usage), fraction: cluster.usage,
                       color: Thresholds.usage(cluster.usage).color(default: .blue))
            }
        }
    }
}

struct MemoryModule: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        let m = store.memory
        Module(title: "Memória", symbol: "memorychip",
               trailing: m.map { "\(Format.bytes(Int64($0.used))) de \(Format.bytes(Int64($0.total)))" }, detail: .memory) {
            StackedBar(parts: m.map { [(Double($0.app), Color.teal), (Double($0.wired), .indigo), (Double($0.compressed), .pink)] } ?? [],
                       total: Double(m?.total ?? 1))
            HStack(spacing: 12) {
                Legend(color: .teal, title: "Apps", value: m.map { Format.bytes(Int64($0.app)) } ?? "—")
                Legend(color: .indigo, title: "Wired", value: m.map { Format.bytes(Int64($0.wired)) } ?? "—")
                Legend(color: .pink, title: "Compr.", value: m.map { Format.bytes(Int64($0.compressed)) } ?? "—")
            }
            HStack {
                let level = m.map { Thresholds.pressure($0.pressure) } ?? .normal
                Text("Pressão").foregroundStyle(.secondary)
                Text(["normal", "alta", "crítica"][level.rawValue]).foregroundStyle(level.color(default: .primary))
                Spacer()
                Text("Swap").foregroundStyle(.secondary)
                Text(m.map { Format.bytes(Int64($0.swapUsed)) } ?? "—").monospacedDigit()
            }
            .font(.caption)
        }
    }
}

struct TemperatureModule: View {
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    var body: some View {
        let s = store.sensors
        Module(title: "Temperaturas", symbol: "thermometer.medium") {
            // Antes da 1ª leitura mostra todas; depois só as que este Mac tem (varia por chip).
            ForEach([SensorGroup.cpu, .gpu, .soc, .ssd].filter { s == nil || s?.groups[$0] != nil }, id: \.self) { group in
                row(group, s?.groups[group])
            }
            if s == nil || !(s?.fans.isEmpty ?? true) {
                InfoRow(label: "Ventoinhas", value: s.flatMap { MetricSummary.fanSummary($0.fans) } ?? "—")
            }
        }
    }

    /// Nome, temperatura média e barra de 20–100 °C; a cor só muda quando o máximo do grupo esquenta.
    private func row(_ group: SensorGroup, _ temp: GroupTemperature?) -> some View {
        let level = temp.map { Thresholds.temperature($0.maximum) } ?? .normal
        return BarRow(label: group == .soc ? "SoC" : group.title,
                      value: temp.map { Format.temperature($0.average, unit: prefs.temperatureUnit) } ?? "—",
                      fraction: temp.map { ($0.average - 20) / 80 } ?? 0,
                      color: level.color(default: .green))
    }
}

struct BatteryModule: View {
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    var body: some View {
        let b = store.battery
        Module(title: "Bateria", symbol: MetricSummary.symbol(for: .battery, in: store)) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(b.map { "\($0.percent)%" } ?? "—").font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(b.map { $0.isCharging ? "carregando" : $0.isPluggedIn ? "na tomada" : $0.minutesRemaining.map(Format.minutes) ?? "bateria" } ?? "")
                    .font(.caption).foregroundStyle(.secondary)
            }
            InfoRow(label: "Ciclos", value: b.map { "\($0.cycleCount)" } ?? "—")
            Group {
                InfoRow(label: "Saúde", value: b.map { "\(Int(($0.health * 100).rounded()))%" } ?? "—",
                        level: b.map { Thresholds.health($0.health) } ?? .normal)
                InfoRow(label: "Consumo", value: b?.systemWatts.map { $0.formatted(.number.precision(.fractionLength(1))) + " W" } ?? "—")
                if let w = b?.adapterWatts { InfoRow(label: "Carregador", value: "\(w) W") }
                if let t = store.sensors?.groups[.battery] {
                    InfoRow(label: "Temperatura", value: Format.temperature(t.maximum, unit: prefs.temperatureUnit),
                            level: Thresholds.temperature(t.maximum))
                }
            }
        }
    }
}

struct NetworkModule: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        Module(title: "Rede", symbol: "network") {
            RateRow(symbol: "arrow.down", value: store.network?.downPerSecond, history: store.history(.netDown).values, color: .blue)
            RateRow(symbol: "arrow.up", value: store.network?.upPerSecond, history: store.history(.netUp).values, color: .green)
        }
    }
}

struct DiskModule: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        let d = store.disk
        Module(title: "Disco", symbol: "internaldrive", detail: .disk) {
            RateRow(symbol: "arrow.down.doc", value: d?.readPerSecond, history: store.history(.diskRead).values, color: .cyan)
            RateRow(symbol: "arrow.up.doc", value: d?.writePerSecond, history: store.history(.diskWrite).values, color: .pink)
            BarRow(label: "Livre", value: d.map { Format.disk($0.freeBytes) } ?? "—",
                   fraction: d.map { $0.totalBytes > 0 ? 1 - Double($0.freeBytes) / Double($0.totalBytes) : 0 } ?? 0, color: .orange)
        }
    }
}

// MARK: Componentes

struct Module<Content: View>: View {
    var title: String
    var symbol: String
    var trailing: String? = nil
    /// Com detalhamento, o card inteiro é clicável e mostra uma seta.
    var detail: ProcessDetail? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).kerning(0.4)
                Spacer()
                if let trailing { Text(trailing).font(.caption).monospacedDigit() }
                if detail != nil { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary) }
            }
            .foregroundStyle(.secondary)
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12))
        .opensDetail(detail)
    }
}

/// Torna a view um botão que abre o detalhamento, com realce discreto no hover.
struct OpensDetail: ViewModifier {
    var detail: ProcessDetail?
    @Environment(PanelRouter.self) private var router
    @State private var hover = false

    func body(content: Content) -> some View {
        if let detail {
            Button { router.go(.process(detail)) } label: { content.contentShape(.rect(cornerRadius: 12)) }
                .buttonStyle(.plain)
                .overlay {
                    RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(hover ? 0.05 : 0)).allowsHitTesting(false)
                }
                .onHover { hover = $0 }
        } else {
            content
        }
    }
}

extension View {
    func opensDetail(_ detail: ProcessDetail?) -> some View { modifier(OpensDetail(detail: detail)) }
}

struct Ring: View {
    var fraction: Double
    var color: Color
    var value: String
    var label: String
    var chevron = false

    var body: some View {
        let fill = min(max(fraction, 0.005), 1)
        VStack(spacing: 6) {
            // O traço fica dentro do quadro (inset de meio traço): nada vaza para fora de 62 × 62.
            ZStack {
                Circle().inset(by: 3).stroke(Color.primary.opacity(0.09), lineWidth: 6)
                Circle().inset(by: 3)
                    .trim(from: 0, to: fill)
                    .stroke(AngularGradient(colors: Palette.colors(color), center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(360 * fill)),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                // Sem animação: com o menu aberto os valores mudam a cada segundo e a animação
                // redesenhava o painel quadro a quadro (~30% de CPU contra ~5% sem ela).
                Text(value).font(.system(size: 14, weight: .bold, design: .rounded)).monospacedDigit()
                    .minimumScaleFactor(0.7).lineLimit(1).padding(.horizontal, 7)
            }
            .frame(width: 62, height: 62)
            HStack(spacing: 2) {
                Text(label)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold)).foregroundStyle(.tertiary) }
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

struct Bar: View {
    var fraction: Double
    var color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.09))
                Capsule().fill(LinearGradient(colors: Palette.colors(color), startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(4, g.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 5)
    }
}

struct InfoRow: View {
    var label: String
    var value: String
    var level: Level = .normal
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(level.color(default: .primary))
        }
        .font(.caption)
    }
}

struct BarRow: View {
    var label: String
    var value: String
    var fraction: Double
    var color: Color
    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text(label).foregroundStyle(.secondary)
                Spacer()
                Text(value).monospacedDigit()
            }
            .font(.caption)
            Bar(fraction: fraction, color: color)
        }
    }
}

struct StackedBar: View {
    var parts: [(Double, Color)]
    var total: Double
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    Rectangle().fill(LinearGradient(colors: Palette.colors(part.1), startPoint: .leading, endPoint: .trailing)).frame(width: max(0, g.size.width * part.0 / max(total, 1) - 2))
                }
                Spacer(minLength: 0)
            }
            .background(Color.primary.opacity(0.1))
            .clipShape(Capsule())
        }
        .frame(height: 8)
    }
}

struct Legend: View {
    var color: Color
    var title: String
    var value: String
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).foregroundStyle(.secondary)
            Text(value).monospacedDigit()
        }
        .font(.caption2)
    }
}

struct RateRow: View {
    var symbol: String
    var value: Double?
    var history: [Double]
    var color: Color
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.caption2.weight(.bold)).foregroundStyle(color).frame(width: 12)
            Text(value.map { Format.rate($0) + "B/s" } ?? "—").font(.caption).monospacedDigit()
                .frame(width: 62, alignment: .leading)
            Sparkline(values: history, color: color, range: nil).frame(height: 16)
        }
    }
}

/// Linha + preenchimento em Canvas (leve para redesenhar a cada segundo).
struct Sparkline: View {
    var values: [Double]
    var color: Color
    var range: ClosedRange<Double>? = 0...1

    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let lo = range?.lowerBound ?? 0
            let hi = max(range?.upperBound ?? (values.max() ?? 1), lo + 1e-9)
            let step = size.width / CGFloat(values.count - 1)
            var line = Path()
            for (i, v) in values.enumerated() {
                let p = CGPoint(x: CGFloat(i) * step, y: size.height * (1 - CGFloat((min(max(v, lo), hi) - lo) / (hi - lo))))
                i == 0 ? line.move(to: p) : line.addLine(to: p)
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [color.opacity(0.3), color.opacity(0)]),
                                                  startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}

extension Level {
    /// Cor do nível; no normal usa a cor própria da métrica.
    func color(default normal: Color) -> Color {
        switch self { case .normal: normal; case .warning: .orange; case .critical: .red }
    }
}

/// Pares de cores dos gradientes (anéis e barras): só onde a cor informa algo.
enum Palette {
    static func colors(_ color: Color) -> [Color] {
        switch color {
        case .blue: [rgb(0x5E5CE6), rgb(0x64D2FF)]
        case .purple: [rgb(0xBF5AF2), rgb(0xFF6BD6)]
        case .teal: [rgb(0x30D5C8), rgb(0x64D2FF)]
        case .green: [rgb(0x30D158), rgb(0xA6E85C)]
        case .orange: [rgb(0xFF9F0A), rgb(0xFFB340)]
        case .red: [rgb(0xFF453A), rgb(0xFF6961)]
        case .cyan: [rgb(0x64D2FF), rgb(0x0A84FF)]
        case .pink: [rgb(0xFF375F), rgb(0xFF6BD6)]
        case .indigo: [rgb(0x5E5CE6), rgb(0x7D7AFF)]
        default: [color, color]
        }
    }

    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static func linear(_ color: Color) -> LinearGradient {
        LinearGradient(colors: colors(color), startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
