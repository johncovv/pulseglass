import SwiftUI
import PulseCore

struct MetricDetailView: View {
    let metric: Metric
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    @Environment(AppActions.self) private var actions

    /// Métricas que o popover precisa (a de CPU/GPU também mostra temperatura).
    static func needs(_ metric: Metric) -> Set<Metric> {
        switch metric {
        case .cpu, .gpu: [metric, .sensors]
        case .battery: [.battery, .sensors]
        default: [metric]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(metric.title, systemImage: MetricSummary.symbol(for: metric, in: store))
                .font(.headline)
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) { content }
            }
            PanelFooter()
        }
        .padding(16)
        .frame(width: 320)
    }

    @ViewBuilder private var content: some View {
        switch metric {
        case .cpu: CPUDetail()
        case .gpu: GPUDetail()
        case .memory: MemoryDetail()
        case .sensors: SensorsDetail()
        case .battery: BatteryDetail()
        case .disk: DiskDetail()
        case .network: NetworkDetail()
        }
    }
}

struct BigValue: View {
    var value: String
    var caption: String
    var level: Level = .normal
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(level.color).contentTransition(.numericText())
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct CPUDetail: View {
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .bottom) {
                    BigValue(value: store.cpu.map { Format.percent($0.total) } ?? "—", caption: "uso total",
                             level: store.cpu.map { Thresholds.usage($0.total) } ?? .normal)
                    Spacer()
                    if let t = store.sensors?.groups[.cpu] {
                        BigValue(value: Format.temperature(t.average, unit: prefs.temperatureUnit), caption: "temperatura",
                                 level: Thresholds.temperature(t.maximum))
                    }
                }
                HistorySparkline(history: store.history(.cpu)).frame(height: 44)
            }
        }
        if let cpu = store.cpu {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(cpu.clusters, id: \.name) { c in
                        MetricRow(title: c.name, value: Format.percent(c.usage), level: Thresholds.usage(c.usage))
                        UsageBar(fraction: c.usage, tint: Thresholds.usage(c.usage).tint)
                    }
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(cpu.cores.enumerated()), id: \.offset) { _, u in
                            Capsule().fill(Thresholds.usage(u).tint.opacity(0.85))
                                .frame(height: max(3, 30 * u)).frame(maxHeight: 30, alignment: .bottom)
                        }
                    }
                }
            }
        }
    }
}

struct GPUDetail: View {
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .bottom) {
                    BigValue(value: store.gpu.map { Format.percent($0.utilization) } ?? "—", caption: "uso",
                             level: store.gpu.map { Thresholds.usage($0.utilization) } ?? .normal)
                    Spacer()
                    if let t = store.sensors?.groups[.gpu] {
                        BigValue(value: Format.temperature(t.average, unit: prefs.temperatureUnit), caption: "temperatura",
                                 level: Thresholds.temperature(t.maximum))
                    }
                }
                HistorySparkline(history: store.history(.gpu), tint: .purple).frame(height: 44)
            }
        }
    }
}

struct MemoryDetail: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        if let m = store.memory {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .bottom) {
                        BigValue(value: Format.percent(m.fraction),
                                 caption: "\(Format.bytes(Int64(m.used))) de \(Format.bytes(Int64(m.total)))",
                                 level: Thresholds.pressure(m.pressure))
                        Spacer()
                        Text(m.pressure == .normal ? "Pressão normal" : m.pressure == .warning ? "Pressão alta" : "Pressão crítica")
                            .font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5)
                            .glassEffect(.regular.tint(Thresholds.pressure(m.pressure).tint.opacity(0.5)), in: .capsule)
                    }
                    HistorySparkline(history: store.history(.memory), tint: .teal).frame(height: 44)
                }
            }
            GlassCard {
                VStack(spacing: 6) {
                    MetricRow(title: "Apps", value: Format.bytes(Int64(m.app)))
                    MetricRow(title: "Wired", value: Format.bytes(Int64(m.wired)))
                    MetricRow(title: "Comprimida", value: Format.bytes(Int64(m.compressed)))
                    MetricRow(title: "Swap", value: Format.bytes(Int64(m.swapUsed)), level: m.swapUsed > 4 << 30 ? .warning : .normal)
                }
            }
        } else { GlassCard { Text("Coletando…").foregroundStyle(.secondary) } }
    }
}

struct SensorsDetail: View {
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    var body: some View {
        if let s = store.sensors {
            GlassCard {
                VStack(spacing: 6) {
                    ForEach(SensorGroup.allCases, id: \.self) { g in
                        if let t = s.groups[g] {
                            MetricRow(title: g.title,
                                      value: "\(Format.temperature(t.average, unit: prefs.temperatureUnit))  máx \(Format.temperature(t.maximum, unit: prefs.temperatureUnit))",
                                      level: Thresholds.temperature(t.maximum))
                        }
                    }
                    HistorySparkline(history: store.history(.temperature), range: 20...100, tint: .orange).frame(height: 40)
                }
            }
            if !s.fans.isEmpty {
                GlassCard {
                    VStack(spacing: 6) {
                        ForEach(Array(s.fans.enumerated()), id: \.offset) { i, f in
                            MetricRow(title: "Ventoinha \(i + 1)", value: "\(Int(f.rpm)) rpm")
                            UsageBar(fraction: f.maxRPM > 0 ? f.rpm / f.maxRPM : 0, tint: .cyan)
                        }
                    }
                }
            }
        } else { GlassCard { Text("Sensores indisponíveis").foregroundStyle(.secondary) } }
    }
}

struct BatteryDetail: View {
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs
    var body: some View {
        if let b = store.battery {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .bottom) {
                        BigValue(value: "\(b.percent)%",
                                 caption: b.isCharging ? "carregando" : b.isPluggedIn ? "na tomada" : b.minutesRemaining.map { "\(Format.minutes($0)) restantes" } ?? "na bateria")
                        Spacer()
                        BigValue(value: "\(b.cycleCount)", caption: "de \(b.designCycleCount) ciclos")
                    }
                    UsageBar(fraction: Double(b.cycleCount) / Double(max(b.designCycleCount, 1)), tint: .green)
                }
            }
            GlassCard {
                VStack(spacing: 6) {
                    MetricRow(title: "Saúde", value: Format.percent(b.health), level: Thresholds.health(b.health))
                    if let w = b.systemWatts { MetricRow(title: "Consumo do sistema", value: String(format: "%.1f W", w)) }
                    if let w = b.batteryWatts { MetricRow(title: w >= 0 ? "Entrando na bateria" : "Saindo da bateria", value: String(format: "%.1f W", abs(w))) }
                    if let w = b.adapterWatts { MetricRow(title: "Carregador", value: "\(w) W") }
                    if let t = store.sensors?.groups[.battery] {
                        MetricRow(title: "Temperatura", value: Format.temperature(t.maximum, unit: prefs.temperatureUnit), level: Thresholds.temperature(t.maximum))
                    }
                }
            }
        } else { GlassCard { Text("Sem bateria").foregroundStyle(.secondary) } }
    }
}

struct DiskDetail: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        GlassCard {
            VStack(spacing: 8) {
                MetricRow(title: "Leitura", value: store.disk.map { Format.rate($0.readPerSecond) + "B/s" } ?? "—")
                HistorySparkline(history: store.history(.diskRead), range: nil, tint: .blue).frame(height: 30)
                MetricRow(title: "Escrita", value: store.disk.map { Format.rate($0.writePerSecond) + "B/s" } ?? "—")
                HistorySparkline(history: store.history(.diskWrite), range: nil, tint: .pink).frame(height: 30)
            }
        }
        if let d = store.disk, d.totalBytes > 0 {
            GlassCard {
                VStack(spacing: 6) {
                    MetricRow(title: "Livre", value: "\(Format.bytes(d.freeBytes)) de \(Format.bytes(d.totalBytes))")
                    UsageBar(fraction: 1 - Double(d.freeBytes) / Double(d.totalBytes))
                }
            }
        }
    }
}

struct NetworkDetail: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        GlassCard {
            VStack(spacing: 8) {
                MetricRow(title: "Download", value: store.network.map { Format.rate($0.downPerSecond) + "B/s" } ?? "—")
                HistorySparkline(history: store.history(.netDown), range: nil, tint: .blue).frame(height: 30)
                MetricRow(title: "Upload", value: store.network.map { Format.rate($0.upPerSecond) + "B/s" } ?? "—")
                HistorySparkline(history: store.history(.netUp), range: nil, tint: .green).frame(height: 30)
            }
        }
        if let n = store.network {
            GlassCard {
                VStack(spacing: 6) {
                    MetricRow(title: "Baixado na sessão", value: Format.bytes(Int64(n.sessionDown)))
                    MetricRow(title: "Enviado na sessão", value: Format.bytes(Int64(n.sessionUp)))
                }
            }
        }
    }
}

struct PanelFooter: View {
    @Environment(AppActions.self) private var actions
    var body: some View {
        HStack {
            Menu {
                ForEach(WidgetSize.allCases, id: \.self) { s in Button(s.title) { actions.addWidget(s) } }
            } label: { Label("Widget", systemImage: "plus.square.on.square") }
                .menuStyle(.button).fixedSize()
            Button(actions.isEditing ? "Concluir" : "Editar", systemImage: "hand.draw") { actions.toggleEditMode() }
            Spacer()
            Button("Ajustes", systemImage: "gearshape") { actions.openSettings() }.labelStyle(.iconOnly)
            Button("Sair", systemImage: "power") { actions.quit() }.labelStyle(.iconOnly)
        }
        .buttonStyle(.glass)
        .controlSize(.small)
    }
}
