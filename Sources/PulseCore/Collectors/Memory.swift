import Darwin

public struct VMCounts: Sendable, Equatable {
    public var internalPages, purgeablePages, wiredPages, compressedPages: UInt64
    public init(internalPages: UInt64, purgeablePages: UInt64, wiredPages: UInt64, compressedPages: UInt64) {
        self.internalPages = internalPages; self.purgeablePages = purgeablePages
        self.wiredPages = wiredPages; self.compressedPages = compressedPages
    }
}

public enum MemoryMath {
    public static func reading(counts: VMCounts, pageSize: UInt64, total: UInt64, swapUsed: UInt64, pressureLevel: Int32) -> MemoryReading {
        let appPages = counts.internalPages > counts.purgeablePages ? counts.internalPages - counts.purgeablePages : 0
        return MemoryReading(total: total, app: appPages * pageSize, wired: counts.wiredPages * pageSize,
                             compressed: counts.compressedPages * pageSize, swapUsed: swapUsed,
                             pressure: MemoryPressure(rawValue: Int(pressureLevel)) ?? .normal)
    }
}

public struct MemoryCollector: Collector {
    private static let host = mach_host_self()
    private let total = Sysctl.value("hw.memsize", UInt64.self) ?? 0
    public init() {}

    public mutating func sample(at now: ContinuousClock.Instant) -> MemoryReading? {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(Self.host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        let counts = VMCounts(internalPages: UInt64(stats.internal_page_count), purgeablePages: UInt64(stats.purgeable_count),
                              wiredPages: UInt64(stats.wire_count), compressedPages: UInt64(stats.compressor_page_count))
        let swap = Sysctl.value("vm.swapusage", xsw_usage.self)?.xsu_used ?? 0
        let pressure = Sysctl.value("kern.memorystatus_vm_pressure_level", Int32.self) ?? 1
        return MemoryMath.reading(counts: counts, pageSize: UInt64(getpagesize()), total: total,
                                  swapUsed: swap, pressureLevel: pressure)
    }
}
