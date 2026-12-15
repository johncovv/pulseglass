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
        case .battery: s.battery.map { "\($0.percent)%" } ?? "—"
        case .network: s.network.map { "↓\(Format.rate($0.downPerSecond)) ↑\(Format.rate($0.upPerSecond))" } ?? "—"
        case .disk: s.disk.map { "R \(Format.rate($0.readPerSecond)) W \(Format.rate($0.writePerSecond))" } ?? "—"
        }
    }

    public static func level(for metric: Metric, in s: MetricsStore) -> Level {
        switch metric {
        case .cpu: s.cpu.map { Thresholds.usage($0.total) } ?? .normal
        case .gpu: s.gpu.map { Thresholds.usage($0.utilization) } ?? .normal
        case .memory: s.memory.map { Thresholds.pressure($0.pressure) } ?? .normal
        case .sensors: s.sensors?.headline.map { Thresholds.temperature($0) } ?? .normal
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

    /// Valor curto de um item da menu bar.
    public static func barValue(_ item: BarItem, in s: MetricsStore, unit: TemperatureUnit) -> String {
        item == .cycles ? s.battery.map { "\($0.cycleCount)" } ?? "—" : value(for: item.metric, in: s, unit: unit)
    }

    /// SF Symbol de um item da menu bar.
    public static func barSymbol(_ item: BarItem, in s: MetricsStore) -> String {
        item == .cycles ? "arrow.trianglehead.2.clockwise.rotate.90" : symbol(for: item.metric, in: s)
    }

    /// Métricas vigiadas para alerta mesmo quando não aparecem na barra.
    public static let watched: Set<Metric> = [.sensors, .memory]

    /// Pior nível entre temperatura e pressão de memória: colore o item da barra.
    public static func alertLevel(in s: MetricsStore) -> Level {
        [level(for: .sensors, in: s), level(for: .memory, in: s)].max() ?? .normal
    }

    /// Métricas padrão da barra.
    public static let defaultMenuBar: [BarItem] = [.cpu, .memory]

    /// Lista da barra sem repetições; vazia volta ao padrão.
    public static func clampMenuBar(_ metrics: [BarItem]) -> [BarItem] {
        var seen = Set<BarItem>()
        let unique = metrics.filter { seen.insert($0).inserted }
        return unique.isEmpty ? defaultMenuBar : unique
    }

    /// Velocidade das ventoinhas em % do máximo; "paradas" quando todas estão em 0 (Apple Silicon frio).
    /// `nil` quando o Mac não tem ventoinha (ex.: MacBook Air).
    nonisolated public static func fanSummary(_ fans: [FanReading]) -> String? {
        guard !fans.isEmpty else { return nil }
        if fans.allSatisfy({ $0.rpm < 1 }) { return "paradas" }
        guard fans.allSatisfy({ $0.maxRPM > 0 }) else { return "—" }
        return fans.map { Format.percent($0.rpm / $0.maxRPM) }.joined(separator: " · ")
    }
}
