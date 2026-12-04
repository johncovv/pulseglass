public struct Intervals: Codable, Equatable, Sendable {
    public var seconds: [Metric: Int]
    public init(seconds: [Metric: Int]) { self.seconds = seconds }

    public static let `default` = Intervals(seconds: [
        .cpu: 2, .gpu: 2, .network: 2, .sensors: 3, .memory: 5, .disk: 5, .battery: 30,
    ])

    public func interval(for metric: Metric, fast: Bool) -> Int {
        if fast { return metric == .battery ? 10 : 1 }
        return max(1, seconds[metric] ?? Self.default.seconds[metric] ?? 2)
    }
}

public struct SampleSchedule: Sendable {
    private var lastRun: [Metric: Int] = [:]
    public init() {}

    public mutating func due(tick: Int, demanded: Set<Metric>, fast: Bool, intervals: Intervals) -> Set<Metric> {
        for metric in lastRun.keys where !demanded.contains(metric) { lastRun[metric] = nil }
        var due = Set<Metric>()
        for metric in demanded {
            if let last = lastRun[metric], tick - last < intervals.interval(for: metric, fast: fast) { continue }
            due.insert(metric)
            lastRun[metric] = tick
        }
        return due
    }

    /// Faz a métrica rodar de novo no próximo tique (usado quando um delta ainda não tinha base).
    public mutating func retry(_ metric: Metric) { lastRun[metric] = nil }
}
