import Foundation

public enum TemperatureUnit: String, Codable, CaseIterable, Sendable { case celsius, fahrenheit }

public enum Level: Int, Sendable, Comparable {
    case normal, warning, critical
    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

public enum Format {
    public static func percent(_ fraction: Double) -> String { "\(Int((min(max(fraction, 0), 1) * 100).rounded()))%" }

    public static func temperature(_ celsius: Double, unit: TemperatureUnit) -> String {
        let v = unit == .celsius ? celsius : celsius * 9 / 5 + 32
        return "\(Int(v.rounded()))°"
    }

    /// Bytes por segundo, curto para caber na menu bar.
    public static func rate(_ bytesPerSecond: Double) -> String {
        let k = bytesPerSecond / 1_000
        if k < 1_000 { return "\(Int(k.rounded())) K" }
        let m = k / 1_000
        if m < 1_000 { return m < 10 ? String(format: "%.1f M", m) : "\(Int(m.rounded())) M" }
        return String(format: "%.1f G", m / 1_000)
    }

    public static func bytes(_ value: Int64) -> String { value.formatted(.byteCount(style: .memory)) }

    /// Tamanho em disco em base 1000, como o Finder e os Ajustes do Sistema mostram.
    public static func disk(_ value: Int64) -> String { value < 1_000 ? "0 MB" : value.formatted(.byteCount(style: .file)) }

    public static func minutes(_ m: Int) -> String { m < 60 ? "\(m) min" : String(format: "%dh%02d", m / 60, m % 60) }
}

public enum Thresholds {
    public static func usage(_ f: Double) -> Level { f < 0.7 ? .normal : f < 0.9 ? .warning : .critical }
    /// Sem ventoinha (MacBook Air) o chip trabalha 15 °C mais quente por projeto antes de reduzir o ritmo.
    public static func temperature(_ c: Double, fanless: Bool = !SystemInfo.hasFans) -> Level {
        let t = fanless ? c - 15 : c
        return t < 70 ? .normal : t < 85 ? .warning : .critical
    }
    public static func health(_ h: Double) -> Level { h >= 0.8 ? .normal : h >= 0.7 ? .warning : .critical }
    public static func pressure(_ p: MemoryPressure) -> Level {
        switch p { case .normal: .normal; case .warning: .warning; case .critical: .critical }
    }
}
