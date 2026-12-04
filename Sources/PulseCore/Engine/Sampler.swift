/// Dono dos coletores. Roda fora da main thread; só amostra o que foi pedido e venceu o intervalo.
public actor Sampler {
    private var cpu = CPUCollector()
    private var memory = MemoryCollector()
    private var gpu = GPUCollector()
    private var sensors = SensorCollector()
    private var battery = BatteryCollector()
    private var disk = DiskCollector()
    private var network = NetworkCollector()
    private var schedule = SampleSchedule()
    private var lastDemanded: Set<Metric> = []

    public init() {}

    public func tick(_ tick: Int, at now: ContinuousClock.Instant, demanded: Set<Metric>, fast: Bool, intervals: Intervals) -> Snapshot {
        for metric in lastDemanded.subtracting(demanded) { reset(metric) }
        lastDemanded = demanded
        var snapshot = Snapshot()
        for metric in schedule.due(tick: tick, demanded: demanded, fast: fast, intervals: intervals) {
            switch metric {
            case .cpu: snapshot.cpu = cpu.sample(at: now)
            case .memory: snapshot.memory = memory.sample(at: now)
            case .gpu: snapshot.gpu = gpu.sample(at: now)
            case .sensors: snapshot.sensors = sensors.sample(at: now)
            case .battery: snapshot.battery = battery.sample(at: now)
            case .disk: snapshot.disk = disk.sample(at: now)
            case .network: snapshot.network = network.sample(at: now)
            }
            if metric.isDelta && !snapshot.has(metric) { schedule.retry(metric) }
        }
        return snapshot
    }

    /// Esquece a base dos deltas para não misturar uma média longa quando a métrica voltar a ser vista.
    private func reset(_ metric: Metric) {
        switch metric {
        case .cpu: cpu = CPUCollector()
        case .disk: disk = DiskCollector()
        case .network: network = NetworkCollector()
        default: break
        }
    }
}
