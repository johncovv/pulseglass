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
}
