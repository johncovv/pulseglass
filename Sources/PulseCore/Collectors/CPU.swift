import Darwin
import IOKit
import Foundation

public struct CoreTicks: Sendable, Equatable {
    public var user, system, idle, nice: UInt32
    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user; self.system = system; self.idle = idle; self.nice = nice
    }
}

public struct CPUClusterLayout: Sendable, Equatable {
    public var name: String
    /// IDs lógicos dos núcleos deste tipo.
    public var cores: [Int]
    public init(name: String, cores: [Int]) { self.name = name; self.cores = cores }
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
        layout.compactMap { cluster in
            let values = cluster.cores.filter(usages.indices.contains).map { usages[$0] }
            guard !values.isEmpty else { return nil }
            return .init(name: cluster.name, usage: values.reduce(0, +) / Double(values.count))
        }
    }

    /// Junta os núcleos de cada tipo do device tree ("P", "M", "E", do mais rápido ao mais econômico)
    /// a um perflevel (0 = mais rápido). `nil` se as contagens não baterem.
    public static func layout(clusterTypes: [Int: String], levels: [(name: String, count: Int)]) -> [CPUClusterLayout]? {
        let rank = ["P": 0, "M": 1, "E": 2]
        let types = Set(clusterTypes.values).sorted { (rank[$0] ?? 9, $0) < (rank[$1] ?? 9, $1) }
        guard types.count == levels.count else { return nil }
        let layout = zip(types, levels).map { type, level in
            CPUClusterLayout(name: level.name, cores: clusterTypes.filter { $0.value == type }.keys.sorted())
        }
        guard zip(layout, levels).allSatisfy({ $0.cores.count == $1.count }) else { return nil }
        // Mesma ordem dos IDs lógicos (o tipo com o núcleo 0 primeiro), como o macOS lista.
        return layout.sorted { ($0.cores.first ?? 0) < ($1.cores.first ?? 0) }
    }
}

public enum CPUTopology {
    /// Tipo de cada núcleo lido do hardware; se faltar, assume os IDs em blocos a partir do perflevel
    /// de índice mais alto (ex.: M5 Pro: Performance 0–9, Super 10–14). Chips Ultra intercalam os blocos.
    public static func layout() -> [CPUClusterLayout] {
        let count = Int(Sysctl.value("hw.nperflevels", Int32.self) ?? 0)
        let levels = (0..<count).compactMap { i -> (name: String, count: Int)? in
            guard let n = Sysctl.value("hw.perflevel\(i).logicalcpu", Int32.self) else { return nil }
            return (Sysctl.string("hw.perflevel\(i).name") ?? "Cluster \(i)", Int(n))
        }
        if let layout = CPUMath.layout(clusterTypes: clusterTypes(), levels: levels) { return layout }
        var start = 0
        return levels.reversed().map { level in
            defer { start += level.count }
            return CPUClusterLayout(name: level.name, cores: Array(start..<start + level.count))
        }
    }

    /// `IODeviceTree:/cpus/*`: "logical-cpu-id" → "cluster-type" ("E", "M", "P").
    static func clusterTypes() -> [Int: String] {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpus != 0 else { return [:] }
        defer { IOObjectRelease(cpus) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpus, kIODeviceTreePlane, &iterator) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }
        var result: [Int: String] = [:]
        while case let cpu = IOIteratorNext(iterator), cpu != 0 {
            defer { IOObjectRelease(cpu) }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(cpu, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            guard let id = (property("logical-cpu-id") as? NSNumber)?.intValue,
                  let type = (property("cluster-type") as? Data).map({ String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }),
                  !type.isEmpty else { continue }
            result[id] = type
        }
        return result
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
