import Foundation

public struct DiskCollector: Collector {
    private var previous: (read: UInt64, write: UInt64, at: ContinuousClock.Instant)?
    public init() {}

    public mutating func sample(at now: ContinuousClock.Instant) -> DiskReading? {
        var read: UInt64 = 0, write: UInt64 = 0
        for case let stats as [String: Any] in IORegistry.values(forKey: "Statistics", matching: "IOBlockStorageDriver") {
            read += (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            write += (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        defer { previous = (read, write, now) }
        guard let previous else { return nil }
        let seconds = (now - previous.at).seconds
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        return DiskReading(readPerSecond: RateMath.rate(previous: previous.read, current: read, seconds: seconds) ?? 0,
                           writePerSecond: RateMath.rate(previous: previous.write, current: write, seconds: seconds) ?? 0,
                           freeBytes: values?.volumeAvailableCapacityForImportantUsage ?? 0,
                           totalBytes: Int64(values?.volumeTotalCapacity ?? 0))
    }
}
