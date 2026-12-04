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

    /// Linhas do submenu de detalhes de cada métrica.
    public static func details(for metric: Metric, in s: MetricsStore, unit: TemperatureUnit) -> [DetailRow] {
        func t(_ c: Double) -> String { Format.temperature(c, unit: unit) }
        func watts(_ w: Double) -> String { String(format: "%.1f W", w) }
        var rows: [DetailRow] = []
        switch metric {
        case .cpu:
            guard let c = s.cpu else { break }
            rows.append(DetailRow(title: "Uso total", value: Format.percent(c.total), level: Thresholds.usage(c.total)))
            rows += c.clusters.map { DetailRow(title: "Núcleos \($0.name)", value: Format.percent($0.usage), level: Thresholds.usage($0.usage)) }
            if let g = s.sensors?.groups[.cpu] {
                rows.append(DetailRow(title: "Temperatura", value: "\(t(g.average)) · máx \(t(g.maximum))", level: Thresholds.temperature(g.maximum)))
            }
        case .gpu:
            guard let g = s.gpu else { break }
            rows.append(DetailRow(title: "Uso", value: Format.percent(g.utilization), level: Thresholds.usage(g.utilization)))
            if let temp = s.sensors?.groups[.gpu] {
                rows.append(DetailRow(title: "Temperatura", value: "\(t(temp.average)) · máx \(t(temp.maximum))", level: Thresholds.temperature(temp.maximum)))
            }
        case .memory:
            guard let m = s.memory else { break }
            let pressure = ["normal", "alta", "crítica"][Thresholds.pressure(m.pressure).rawValue]
            rows = [
                DetailRow(title: "Em uso", value: "\(Format.bytes(Int64(m.used))) de \(Format.bytes(Int64(m.total)))"),
                DetailRow(title: "Pressão", value: pressure, level: Thresholds.pressure(m.pressure)),
                DetailRow(title: "Apps", value: Format.bytes(Int64(m.app))),
                DetailRow(title: "Wired", value: Format.bytes(Int64(m.wired))),
                DetailRow(title: "Comprimida", value: Format.bytes(Int64(m.compressed))),
                DetailRow(title: "Swap", value: Format.bytes(Int64(m.swapUsed)), level: m.swapUsed > 4 << 30 ? .warning : .normal),
            ]
        case .sensors:
            guard let sensors = s.sensors else { break }
            rows = SensorGroup.allCases.compactMap { g in
                sensors.groups[g].map { DetailRow(title: g.title, value: "\(t($0.average)) · máx \(t($0.maximum))", level: Thresholds.temperature($0.maximum)) }
            }
            rows += sensors.fans.enumerated().map { DetailRow(title: "Ventoinha \($0.offset + 1)", value: "\(Int($0.element.rpm)) rpm") }
        case .battery:
            guard let b = s.battery else { break }
            let state = b.isCharging ? "Carregando" : b.isPluggedIn ? "Na tomada" : b.minutesRemaining.map { "\(Format.minutes($0)) restantes" } ?? "Na bateria"
            rows = [
                DetailRow(title: "Carga", value: "\(b.percent)%"),
                DetailRow(title: "Estado", value: state),
                DetailRow(title: "Ciclos", value: "\(b.cycleCount) de \(b.designCycleCount)"),
                DetailRow(title: "Saúde", value: Format.percent(b.health), level: Thresholds.health(b.health)),
            ]
            if let w = b.systemWatts { rows.append(DetailRow(title: "Consumo do sistema", value: watts(w))) }
            if let w = b.adapterWatts { rows.append(DetailRow(title: "Carregador", value: "\(w) W")) }
            if let g = s.sensors?.groups[.battery] { rows.append(DetailRow(title: "Temperatura", value: t(g.maximum), level: Thresholds.temperature(g.maximum))) }
        case .disk:
            guard let d = s.disk else { break }
            rows = [
                DetailRow(title: "Leitura", value: Format.rate(d.readPerSecond) + "B/s"),
                DetailRow(title: "Escrita", value: Format.rate(d.writePerSecond) + "B/s"),
                DetailRow(title: "Livre", value: "\(Format.bytes(d.freeBytes)) de \(Format.bytes(d.totalBytes))"),
            ]
        case .network:
            guard let n = s.network else { break }
            rows = [
                DetailRow(title: "Download", value: Format.rate(n.downPerSecond) + "B/s"),
                DetailRow(title: "Upload", value: Format.rate(n.upPerSecond) + "B/s"),
                DetailRow(title: "Baixado na sessão", value: Format.bytes(Int64(n.sessionDown))),
                DetailRow(title: "Enviado na sessão", value: Format.bytes(Int64(n.sessionUp))),
            ]
        }
        return rows.isEmpty ? [DetailRow(title: "Coletando…", value: "")] : rows
    }
}

public struct DetailRow: Sendable, Equatable {
    public var title: String
    public var value: String
    public var level: Level
    public init(title: String, value: String, level: Level = .normal) { self.title = title; self.value = value; self.level = level }
}
