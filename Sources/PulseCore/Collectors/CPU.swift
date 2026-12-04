import Darwin
import Foundation

public struct CoreTicks: Sendable, Equatable {
    public var user, system, idle, nice: UInt32
    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user; self.system = system; self.idle = idle; self.nice = nice
    }
}

public struct CPUClusterLayout: Sendable, Equatable {
    public var name: String
    public var count: Int
    public init(name: String, count: Int) { self.name = name; self.count = count }
}

public enum CPUMath {
    /// Uso por núcleo (0...1). Subtração com `&-` cobre contadores de 32 bits que dão a volta.
    public static func usage(previous: [CoreTicks], current: [CoreTicks]) -> [Double] {
        zip(previous, current).map { p, c in
            let busy = Double(c.user &- p.user) + Double(c.system &- p.system) + Double(c.nice &- p.nice)
            let total = busy + Double(c.idle &- p.idle)
            return total > 0 ? min(max(busy / total, 0), 1) : 0
        }
    }

    public static func clusters(usages: [Double], layout: [CPUClusterLayout]) -> [CPUReading.Cluster] {
        var start = 0
        return layout.compactMap { cluster in
            let end = min(start + cluster.count, usages.count)
            defer { start = end }
            guard end > start else { return nil }
            let slice = usages[start..<end]
            return .init(name: cluster.name, usage: slice.reduce(0, +) / Double(slice.count))
        }
    }
}

public enum CPUTopology {
    /// Os IDs lógicos começam pelo perflevel de índice mais alto (ex.: M5 Pro: Performance 0–9, Super 10–14).
    public static func layout() -> [CPUClusterLayout] {
        let levels = Int(Sysctl.value("hw.nperflevels", Int32.self) ?? 0)
        guard levels > 0 else { return [] }
        return (0..<levels).reversed().compactMap { i in
            guard let count = Sysctl.value("hw.perflevel\(i).logicalcpu", Int32.self) else { return nil }
            return CPUClusterLayout(name: Sysctl.string("hw.perflevel\(i).name") ?? "Cluster \(i)", count: Int(count))
        }
    }

    private static let host = mach_host_self()

    static func readTicks() -> [CoreTicks]? {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        return (0..<Int(count)).map { i in
            let base = i * Int(CPU_STATE_MAX)
            return CoreTicks(user: UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                             system: UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                             idle: UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                             nice: UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }
    }
}

public struct CPUCollector: Collector {
    private var previous: [CoreTicks]?
    private let layout = CPUTopology.layout()
    public init() {}

    public mutating func sample(at now: ContinuousClock.Instant) -> CPUReading? {
        guard let current = CPUTopology.readTicks() else { return nil }
        defer { previous = current }
        guard let previous, previous.count == current.count, !current.isEmpty else { return nil }
        let cores = CPUMath.usage(previous: previous, current: current)
        return CPUReading(total: cores.reduce(0, +) / Double(cores.count),
                          clusters: CPUMath.clusters(usages: cores, layout: layout),
                          cores: cores)
    }
}
