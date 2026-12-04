public enum GPUParser {
    public static func reading(from stats: [String: Any]) -> GPUReading? {
        guard let value = stats["Device Utilization %"] as? Int else { return nil }
        return GPUReading(utilization: min(max(Double(value) / 100, 0), 1))
    }
}

public struct GPUCollector: Collector {
    public init() {}
    public mutating func sample(at now: ContinuousClock.Instant) -> GPUReading? {
        IORegistry.values(forKey: "PerformanceStatistics", matching: "IOAccelerator")
            .lazy.compactMap { ($0 as? [String: Any]).flatMap(GPUParser.reading(from:)) }.first
    }
}
