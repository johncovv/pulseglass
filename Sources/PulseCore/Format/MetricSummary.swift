import Foundation

/// Texto curto e símbolo de cada métrica (usado na barra e nos widgets pequenos).
@MainActor
public enum MetricSummary {
    public static func value(for metric: Metric, in s: MetricsStore, unit: TemperatureUnit) -> String {
        switch metric {
        case .cpu: s.cpu.map { Format.percent($0.total) } ?? "—"
        case .gpu: s.gpu.map { Format.percent($0.utilization) } ?? "—"
        case .memory: s.memory.map { Format.percent($0.fraction) } ?? "—"
        case .sensors: s.sensors?.headline.map { Format.temperature($0, unit: unit) } ?? "—"
        case .battery: s.battery.map { "\($0.percent)% ↻\($0.cycleCount)" } ?? "—"
        case .network: s.network.map { "↓\(Format.rate($0.downPerSecond)) ↑\(Format.rate($0.upPerSecond))" } ?? "—"
        case .disk: s.disk.map { "R \(Format.rate($0.readPerSecond)) W \(Format.rate($0.writePerSecond))" } ?? "—"
        }
    }

    public static func level(for metric: Metric, in s: MetricsStore) -> Level {
        switch metric {
        case .cpu: s.cpu.map { Thresholds.usage($0.total) } ?? .normal
        case .gpu: s.gpu.map { Thresholds.usage($0.utilization) } ?? .normal
        case .memory: s.memory.map { Thresholds.pressure($0.pressure) } ?? .normal
        case .sensors: s.sensors?.headline.map(Thresholds.temperature) ?? .normal
        case .battery: s.battery.map { Thresholds.health($0.health) } ?? .normal
        case .disk, .network: .normal
        }
    }

    public static func symbol(for metric: Metric, in s: MetricsStore) -> String {
        switch metric {
        case .cpu: return "cpu"
        case .gpu: return "display"
        case .memory: return "memorychip"
        case .sensors: return "thermometer.medium"
        case .disk: return "internaldrive"
        case .network: return "arrow.up.arrow.down"
        case .battery:
            guard let b = s.battery else { return "battery.100percent" }
            let step = [0, 25, 50, 75, 100].min { abs($0 - b.percent) < abs($1 - b.percent) } ?? 100
            return b.isCharging ? "battery.100percent.bolt" : "battery.\(step)percent"
        }
    }

    /// Texto do item único da menu bar: valores das métricas escolhidas separados por " · ".
    public static func menuBarTitle(_ metrics: [Metric], in s: MetricsStore, unit: TemperatureUnit) -> String {
        metrics.map { value(for: $0, in: s, unit: unit) }.joined(separator: " · ")
    }

    /// Métricas vigiadas para alerta mesmo quando não aparecem na barra.
    public static let watched: Set<Metric> = [.sensors, .memory]

    /// Pior nível entre temperatura e pressão de memória: colore o item da barra.
    public static func alertLevel(in s: MetricsStore) -> Level {
        [level(for: .sensors, in: s), level(for: .memory, in: s)].max() ?? .normal
    }

    /// A barra mostra 1 ou 2 métricas.
    public static func clampMenuBar(_ metrics: [Metric]) -> [Metric] {
        metrics.isEmpty ? [.cpu] : Array(metrics.prefix(2))
    }

    /// Seções do menu: poucas linhas, valores relacionados agrupados na mesma linha.
    public static func menuSections(in s: MetricsStore, unit: TemperatureUnit) -> [MenuSection] {
        func t(_ c: Double) -> String { Format.temperature(c, unit: unit) }
        func rate(_ v: Double) -> String { Format.rate(v) + "B/s" }

        var processor: [DetailRow] = []
        if let c = s.cpu {
            processor = c.clusters.map { DetailRow(title: "Núcleos \($0.name)", value: Format.percent($0.usage), level: Thresholds.usage($0.usage)) }
        }

        var memory: [DetailRow] = []
        if let m = s.memory {
            let pressure = ["normal", "alta", "crítica"][Thresholds.pressure(m.pressure).rawValue]
            memory = [
                DetailRow(title: "Em uso", value: "\(Format.bytes(Int64(m.used))) de \(Format.bytes(Int64(m.total)))"),
                DetailRow(title: "Pressão · swap", value: "\(pressure) · \(Format.bytes(Int64(m.swapUsed)))",
                          level: max(Thresholds.pressure(m.pressure), m.swapUsed > 4 << 30 ? .warning : .normal)),
            ]
        }

        var temperatures: [DetailRow] = []
        if let sensors = s.sensors {
            for pair in [[SensorGroup.cpu, .gpu], [.soc, .ssd], [.battery]] {
                let present = pair.compactMap { g in sensors.groups[g].map { (g, $0) } }
                guard !present.isEmpty else { continue }
                temperatures.append(DetailRow(title: present.map { $0.0 == .soc ? "SoC" : $0.0.title }.joined(separator: " · "),
                                              value: present.map { t($0.1.average) }.joined(separator: " · "),
                                              level: present.map { Thresholds.temperature($0.1.maximum) }.max() ?? .normal))
            }
            if !sensors.fans.isEmpty {
                temperatures.append(DetailRow(title: "Ventoinhas", value: sensors.fans.map { "\(Int($0.rpm))" }.joined(separator: " · ") + " rpm"))
            }
        }

        var battery: [DetailRow] = []
        if let b = s.battery {
            let state = b.isCharging ? "carregando" : b.isPluggedIn ? "na tomada" : b.minutesRemaining.map { "\(Format.minutes($0)) restantes" } ?? "na bateria"
            battery = [
                DetailRow(title: "Carga", value: "\(b.percent)% · \(state)"),
                DetailRow(title: "Ciclos", value: "\(b.cycleCount) de \(b.designCycleCount) · saúde \(Int((b.health * 100).rounded()))%",
                          level: Thresholds.health(b.health)),
            ]
            let power = [b.systemWatts.map { String(format: "%.1f W", $0) }, b.adapterWatts.map { "carregador \($0) W" }].compactMap { $0 }
            if !power.isEmpty { battery.append(DetailRow(title: "Consumo", value: power.joined(separator: " · "))) }
        }

        var io: [DetailRow] = []
        if let d = s.disk { io.append(DetailRow(title: "Disco", value: "R \(rate(d.readPerSecond)) · W \(rate(d.writePerSecond))")) }
        if let n = s.network { io.append(DetailRow(title: "Rede", value: "↓ \(rate(n.downPerSecond)) · ↑ \(rate(n.upPerSecond))")) }
        if let d = s.disk, d.totalBytes > 0 {
            io.append(DetailRow(title: "Espaço livre", value: "\(Format.bytes(d.freeBytes)) de \(Format.bytes(d.totalBytes))"))
        }

        let placeholder = [DetailRow(title: "Coletando…", value: "")]
        return [("Processador", processor), ("Memória", memory), ("Temperaturas", temperatures), ("Bateria", battery), ("Disco e rede", io)]
            .map { MenuSection(title: $0.0, rows: $0.1.isEmpty ? placeholder : $0.1) }
    }
}

public struct MenuSection: Sendable, Equatable {
    public var title: String
    public var rows: [DetailRow]
    public init(title: String, rows: [DetailRow]) { self.title = title; self.rows = rows }
}

public struct DetailRow: Sendable, Equatable {
    public var title: String
    public var value: String
    public var level: Level
    public init(title: String, value: String, level: Level = .normal) { self.title = title; self.value = value; self.level = level }
}
