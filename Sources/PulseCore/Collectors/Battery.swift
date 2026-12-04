import Foundation

public enum BatteryParser {
    public static func reading(from p: [String: Any]) -> BatteryReading? {
        guard let current = int(p["CurrentCapacity"]), let max = int(p["MaxCapacity"]), max > 0 else { return nil }
        let plugged = p["ExternalConnected"] as? Bool ?? false
        let charging = p["IsCharging"] as? Bool ?? false
        let health: Double = {
            guard let raw = int(p["AppleRawMaxCapacity"]), let design = int(p["DesignCapacity"]), design > 0 else { return 1 }
            return Double(raw) / Double(design)
        }()
        let minutes: Int? = {
            guard !plugged else { return nil }
            for key in ["TimeRemaining", "AvgTimeToEmpty"] {
                if let m = int(p[key]), m > 0, m < 65535 { return m }
            }
            return nil
        }()
        let batteryWatts: Double? = {
            guard let mv = int(p["Voltage"]), let ma = (p["Amperage"] as? NSNumber)?.int64Value else { return nil }
            return Double(mv) * Double(ma) / 1_000_000
        }()
        let telemetry = p["PowerTelemetryData"] as? [String: Any]
        return BatteryReading(
            percent: current * 100 / max, isCharging: charging, isPluggedIn: plugged,
            cycleCount: int(p["CycleCount"]) ?? 0, designCycleCount: int(p["DesignCycleCount9C"]) ?? 1000,
            health: health, minutesRemaining: minutes,
            systemWatts: int(telemetry?["SystemLoad"]).map { Double($0) / 1000 },
            batteryWatts: batteryWatts,
            adapterWatts: plugged ? int((p["AdapterDetails"] as? [String: Any])?["Watts"]) : nil)
    }

    private static func int(_ any: Any?) -> Int? {
        (any as? NSNumber)?.intValue ?? (any as? Int)
    }
}

public struct BatteryCollector: Collector {
    public init() {}
    public mutating func sample(at now: ContinuousClock.Instant) -> BatteryReading? {
        IORegistry.properties(matching: "AppleSmartBattery").first.flatMap(BatteryParser.reading(from:))
    }
}
