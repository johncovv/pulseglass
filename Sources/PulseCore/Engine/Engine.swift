/// Relógio único: a cada 1 s pergunta o que está sendo visto, amostra fora da main thread e publica no store.
@MainActor
public final class Engine {
    public let store = MetricsStore()
    public let demand = DemandRegistry()
    public var intervals = Intervals.default
    private let sampler = Sampler()
    private var loop: Task<Void, Never>?

    public init() {}

    public func start() {
        guard loop == nil else { return }
        loop = Task { [sampler] in
            let clock = ContinuousClock()
            var next = clock.now
            var tick = 0
            while !Task.isCancelled {
                let snapshot = await sampler.tick(tick, at: clock.now, demanded: demand.demanded,
                                                  fast: demand.fast, intervals: intervals)
                store.apply(snapshot)
                tick += 1
                next = max(next.advanced(by: .seconds(1)), clock.now)
                try? await clock.sleep(until: next, tolerance: .milliseconds(250))
            }
        }
    }

    public func stop() { loop?.cancel(); loop = nil }
}
