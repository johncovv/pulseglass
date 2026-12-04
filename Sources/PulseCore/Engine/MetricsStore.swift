import Observation

public enum Series: CaseIterable, Sendable { case cpu, gpu, memory, temperature, netDown, netUp, diskRead, diskWrite }

public struct RingBuffer: Sendable, Equatable {
    public let capacity: Int
    private var storage: [Double] = []
    private var head = 0
    public init(capacity: Int) { self.capacity = capacity; storage.reserveCapacity(capacity) }

    public mutating func append(_ value: Double) {
        if storage.count < capacity { storage.append(value) } else { storage[head] = value; head = (head + 1) % capacity }
    }
    public var values: [Double] { storage.count < capacity ? storage : Array(storage[head...] + storage[..<head]) }
}

/// Um objeto observável por série: um sparkline só redesenha quando a própria série muda.
@MainActor @Observable
public final class History {
    public private(set) var buffer = RingBuffer(capacity: 60)
    public var values: [Double] { buffer.values }
    func append(_ v: Double) { buffer.append(v) }
}

@MainActor @Observable
public final class MetricsStore {
    public private(set) var cpu: CPUReading?
    public private(set) var memory: MemoryReading?
    public private(set) var gpu: GPUReading?
    public private(set) var sensors: SensorReading?
    public private(set) var battery: BatteryReading?
    public private(set) var disk: DiskReading?
    public private(set) var network: NetworkReading?
    @ObservationIgnored private let histories: [Series: History] = Dictionary(uniqueKeysWithValues: Series.allCases.map { ($0, History()) })

    public init() {}

    public func history(_ series: Series) -> History { histories[series]! }

    public func apply(_ s: Snapshot) {
        if let v = s.cpu { if cpu != v { cpu = v }; histories[.cpu]!.append(v.total) }
        if let v = s.memory { if memory != v { memory = v }; histories[.memory]!.append(v.fraction) }
        if let v = s.gpu { if gpu != v { gpu = v }; histories[.gpu]!.append(v.utilization) }
        if let v = s.sensors { if sensors != v { sensors = v }; if let t = v.headline { histories[.temperature]!.append(t) } }
        if let v = s.battery, battery != v { battery = v }
        if let v = s.disk {
            if disk != v { disk = v }
            histories[.diskRead]!.append(v.readPerSecond); histories[.diskWrite]!.append(v.writePerSecond)
        }
        if let v = s.network {
            if network != v { network = v }
            histories[.netDown]!.append(v.downPerSecond); histories[.netUp]!.append(v.upPerSecond)
        }
    }
}
