import Darwin

public struct NetworkCollector: Collector {
    private var previous: (rx: UInt64, tx: UInt64, at: ContinuousClock.Instant)?
    private var first: (rx: UInt64, tx: UInt64)?
    public init() {}

    public mutating func sample(at now: ContinuousClock.Instant) -> NetworkReading? {
        guard let counters = Self.readCounters() else { return nil }
        if first == nil || counters.rx < first!.rx || counters.tx < first!.tx { first = counters }
        defer { previous = (counters.rx, counters.tx, now) }
        guard let previous, let first else { return nil }
        let seconds = (now - previous.at).seconds
        return NetworkReading(downPerSecond: RateMath.rate(previous: previous.rx, current: counters.rx, seconds: seconds) ?? 0,
                              upPerSecond: RateMath.rate(previous: previous.tx, current: counters.tx, seconds: seconds) ?? 0,
                              sessionDown: counters.rx - first.rx, sessionUp: counters.tx - first.tx)
    }

    /// Soma de bytes de todas as interfaces exceto loopback, via `if_data64` (sem estouro de 32 bits).
    public static func readCounters() -> (rx: UInt64, tx: UInt64)? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return nil }
        var rx: UInt64 = 0, tx: UInt64 = 0
        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let msg = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if msg.ifm_flags & IFF_LOOPBACK == 0 {
                        rx += msg.ifm_data.ifi_ibytes
                        tx += msg.ifm_data.ifi_obytes
                    }
                }
                guard header.ifm_msglen > 0 else { break }
                offset += Int(header.ifm_msglen)
            }
        }
        return (rx, tx)
    }
}
