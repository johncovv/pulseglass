import SwiftUI
import PulseCore

/// Painel do menu: desenhado em SwiftUI sobre o fundo nativo do NSMenu.
struct MenuPanel: View {
    static let width: CGFloat = 360
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                ring(.cpu, store.cpu?.total, .blue)
                ring(.gpu, store.gpu?.utilization, .purple)
                ring(.memory, store.memory?.fraction, .teal)
                ring(.sensors, store.sensors?.headline.map { ($0 - 20) / 80 }, .orange)
            }
            ProcessorModule()
            MemoryModule()
            HStack(alignment: .top, spacing: 10) {
                TemperatureModule()
                BatteryModule()
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 10) {
                NetworkModule()
                DiskModule()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(width: Self.width)
    }

    private func ring(_ metric: Metric, _ fraction: Double?, _ color: Color) -> some View {
        let level = MetricSummary.level(for: metric, in: store)
        return Ring(fraction: fraction ?? 0, color: level.color(default: color),
                    value: MetricSummary.value(for: metric, in: store, unit: prefs.temperatureUnit),
                    label: metric == .sensors ? "Temp." : metric.title)
            .frame(maxWidth: .infinity)
    }
}

// MARK: Módulos

struct ProcessorModule: View {
    /// Mesmas linhas antes dos dados chegarem, para a altura do painel não mudar.
    static let placeholder = CPUTopology.layout().map { CPUReading.Cluster(name: $0.name, usage: 0) }
    @Environment(MetricsStore.self) private var store
    var body: some View {
        Module(title: "Processador", symbol: "cpu", trailing: store.cpu.map { Format.percent($0.total) }) {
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
               trailing: m.map { "\(Format.bytes(Int64($0.used))) de \(Format.bytes(Int64($0.total)))" }) {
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
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow { chip("CPU", s?.groups[.cpu]); chip("GPU", s?.groups[.gpu]) }
                GridRow { chip("SoC", s?.groups[.soc]); chip("SSD", s?.groups[.ssd]) }
            }
            if s == nil || !(s?.fans.isEmpty ?? true) {
                Label((s?.fans ?? []).isEmpty ? "—" : s!.fans.map { "\(Int($0.rpm))" }.joined(separator: " · ") + " rpm", systemImage: "fan")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private func chip(_ title: String, _ temp: GroupTemperature?) -> some View {
        let level = temp.map { Thresholds.temperature($0.maximum) } ?? .normal
        return VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(temp.map { Format.temperature($0.average, unit: prefs.temperatureUnit) } ?? "—")
                .font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(level.color(default: .primary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(level.color(default: .orange).opacity(0.12), in: .rect(cornerRadius: 8))
    }
}

struct BatteryModule: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        let b = store.battery
        Module(title: "Bateria", symbol: MetricSummary.symbol(for: .battery, in: store)) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(b.map { "\($0.percent)%" } ?? "—").font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(b.map { $0.isCharging ? "carregando" : $0.isPluggedIn ? "na tomada" : $0.minutesRemaining.map(Format.minutes) ?? "bateria" } ?? "")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text("Ciclos").foregroundStyle(.secondary)
                Spacer()
                Text(b.map { "\($0.cycleCount)" } ?? "—").monospacedDigit()
            }
            .font(.caption)
            HStack {
                Text("Saúde").foregroundStyle(.secondary)
                Text(b.map { "\(Int(($0.health * 100).rounded()))%" } ?? "—")
                    .foregroundStyle((b.map { Thresholds.health($0.health) } ?? .normal).color(default: .primary))
                Spacer()
                Text(b?.systemWatts.map { String(format: "%.1f W", $0) } ?? "")
            }
            .font(.caption).monospacedDigit()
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
        Module(title: "Disco", symbol: "internaldrive") {
            RateRow(symbol: "arrow.down.doc", value: d?.readPerSecond, history: store.history(.diskRead).values, color: .cyan)
            RateRow(symbol: "arrow.up.doc", value: d?.writePerSecond, history: store.history(.diskWrite).values, color: .pink)
            BarRow(label: "Livre", value: d.map { Format.bytes($0.freeBytes) } ?? "—",
                   fraction: d.map { $0.totalBytes > 0 ? 1 - Double($0.freeBytes) / Double($0.totalBytes) : 0 } ?? 0, color: .gray)
        }
    }
}

// MARK: Componentes

struct Module<Content: View>: View {
    var title: String
    var symbol: String
    var trailing: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).kerning(0.4)
                Spacer()
                if let trailing { Text(trailing).font(.caption).monospacedDigit() }
            }
            .foregroundStyle(.secondary)
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 12))
    }
}

struct Ring: View {
    var fraction: Double
    var color: Color
    var value: String
    var label: String

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: min(max(fraction, 0.005), 1))
                    .stroke(color.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.smooth, value: fraction)
                Text(value).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                    .minimumScaleFactor(0.7).lineLimit(1).padding(.horizontal, 6)
            }
            .frame(width: 56, height: 56)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

struct Bar: View {
    var fraction: Double
    var color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(color.gradient).frame(width: max(4, g.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 5)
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
                    Rectangle().fill(part.1.gradient).frame(width: max(0, g.size.width * part.0 / max(total, 1) - 2))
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
