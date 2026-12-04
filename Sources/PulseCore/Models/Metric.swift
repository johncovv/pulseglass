import Foundation

public enum Metric: String, CaseIterable, Codable, Sendable, Identifiable {
    case cpu, gpu, memory, sensors, battery, disk, network
    public var id: String { rawValue }
    /// Coletores que dependem de duas amostras para produzir valor.
    public var isDelta: Bool { self == .cpu || self == .disk || self == .network }
    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "Memória"
        case .sensors: "Temperatura"
        case .battery: "Bateria"
        case .disk: "Disco"
        case .network: "Rede"
        }
    }
}

public struct CPUReading: Sendable, Equatable {
    public struct Cluster: Sendable, Equatable {
        public var name: String
        public var usage: Double
        public init(name: String, usage: Double) { self.name = name; self.usage = usage }
    }
    public var total: Double          // 0...1
    public var clusters: [Cluster]
    public var cores: [Double]
    public init(total: Double, clusters: [Cluster], cores: [Double]) {
        self.total = total; self.clusters = clusters; self.cores = cores
    }
}

public enum MemoryPressure: Int, Sendable, Equatable { case normal = 1, warning = 2, critical = 4 }

public struct MemoryReading: Sendable, Equatable {
    public var total: UInt64
    public var app: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    public var swapUsed: UInt64
    public var pressure: MemoryPressure
    public var used: UInt64 { app + wired + compressed }
    public var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
    public init(total: UInt64, app: UInt64, wired: UInt64, compressed: UInt64, swapUsed: UInt64, pressure: MemoryPressure) {
        self.total = total; self.app = app; self.wired = wired; self.compressed = compressed
        self.swapUsed = swapUsed; self.pressure = pressure
    }
}

public struct GPUReading: Sendable, Equatable {
    public var utilization: Double    // 0...1
    public init(utilization: Double) { self.utilization = utilization }
}

public enum SensorGroup: String, CaseIterable, Sendable, Codable {
    case cpu, gpu, soc, ssd, battery
    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .soc: "SoC / Memória"
        case .ssd: "SSD"
        case .battery: "Bateria"
        }
    }
}

public struct GroupTemperature: Sendable, Equatable {
    public var average: Double
    public var maximum: Double
    public init(average: Double, maximum: Double) { self.average = average; self.maximum = maximum }
}

public struct FanReading: Sendable, Equatable {
    public var rpm: Double
    public var minRPM: Double
    public var maxRPM: Double
    public init(rpm: Double, minRPM: Double, maxRPM: Double) { self.rpm = rpm; self.minRPM = minRPM; self.maxRPM = maxRPM }
}

public struct SensorReading: Sendable, Equatable {
    public var groups: [SensorGroup: GroupTemperature]
    public var fans: [FanReading]
    public init(groups: [SensorGroup: GroupTemperature], fans: [FanReading]) { self.groups = groups; self.fans = fans }
    /// Temperatura que representa o Mac na menu bar: média da CPU, ou o maior máximo disponível.
    public var headline: Double? { groups[.cpu]?.average ?? groups.values.map(\.maximum).max() }
}

public struct BatteryReading: Sendable, Equatable {
    public var percent: Int
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var cycleCount: Int
    public var designCycleCount: Int
    public var health: Double          // 0...1+ (capacidade real / de fábrica)
    public var minutesRemaining: Int?
    public var systemWatts: Double?
    public var batteryWatts: Double?   // positivo = carregando, negativo = descarregando
    public var adapterWatts: Int?
    public init(percent: Int, isCharging: Bool, isPluggedIn: Bool, cycleCount: Int, designCycleCount: Int,
                health: Double, minutesRemaining: Int?, systemWatts: Double?, batteryWatts: Double?, adapterWatts: Int?) {
        self.percent = percent; self.isCharging = isCharging; self.isPluggedIn = isPluggedIn
        self.cycleCount = cycleCount; self.designCycleCount = designCycleCount; self.health = health
        self.minutesRemaining = minutesRemaining; self.systemWatts = systemWatts
        self.batteryWatts = batteryWatts; self.adapterWatts = adapterWatts
    }
}

public struct DiskReading: Sendable, Equatable {
    public var readPerSecond: Double
    public var writePerSecond: Double
    public var freeBytes: Int64
    public var totalBytes: Int64
    public init(readPerSecond: Double, writePerSecond: Double, freeBytes: Int64, totalBytes: Int64) {
        self.readPerSecond = readPerSecond; self.writePerSecond = writePerSecond
        self.freeBytes = freeBytes; self.totalBytes = totalBytes
    }
}

public struct NetworkReading: Sendable, Equatable {
    public var downPerSecond: Double
    public var upPerSecond: Double
    public var sessionDown: UInt64
    public var sessionUp: UInt64
    public init(downPerSecond: Double, upPerSecond: Double, sessionDown: UInt64, sessionUp: UInt64) {
        self.downPerSecond = downPerSecond; self.upPerSecond = upPerSecond
        self.sessionDown = sessionDown; self.sessionUp = sessionUp
    }
}

/// Resultado de um tique: só os domínios amostrados vêm preenchidos.
public struct Snapshot: Sendable, Equatable {
    public var cpu: CPUReading?
    public var memory: MemoryReading?
    public var gpu: GPUReading?
    public var sensors: SensorReading?
    public var battery: BatteryReading?
    public var disk: DiskReading?
    public var network: NetworkReading?
    public init() {}
    public func has(_ m: Metric) -> Bool {
        switch m {
        case .cpu: cpu != nil
        case .memory: memory != nil
        case .gpu: gpu != nil
        case .sensors: sensors != nil
        case .battery: battery != nil
        case .disk: disk != nil
        case .network: network != nil
        }
    }
}
