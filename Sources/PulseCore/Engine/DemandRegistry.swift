/// Cada superfície visível (item da barra, popover, widget) declara o que precisa.
@MainActor
public final class DemandRegistry {
    private var claims: [String: (metrics: Set<Metric>, fast: Bool)] = [:]
    public init() {}

    public func set(_ id: String, metrics: Set<Metric>, fast: Bool = false) { claims[id] = (metrics, fast) }
    public func remove(_ id: String) { claims[id] = nil }

    public var demanded: Set<Metric> { claims.values.reduce(into: []) { $0.formUnion($1.metrics) } }
    public var fast: Bool { claims.values.contains { $0.fast && !$0.metrics.isEmpty } }
}
