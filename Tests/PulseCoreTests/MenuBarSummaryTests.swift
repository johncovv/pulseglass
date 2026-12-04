import Testing
@testable import PulseCore

@MainActor
struct MenuBarSummaryTests {
    func store() -> MetricsStore {
        let s = MetricsStore()
        var snap = Snapshot()
        snap.cpu = CPUReading(total: 0.18, clusters: [], cores: [0.18])
        snap.sensors = SensorReading(groups: [.cpu: GroupTemperature(average: 52.4, maximum: 60)], fans: [])
        snap.memory = MemoryReading(total: 100, app: 50, wired: 10, compressed: 2, swapUsed: 0, pressure: .normal)
        s.apply(snap)
        return s
    }

    @Test func joinsSelectedMetrics() {
        #expect(MetricSummary.menuBarTitle([.cpu, .sensors], in: store(), unit: .celsius) == "18% · 52°")
    }
    @Test func missingValueShowsDash() {
        #expect(MetricSummary.menuBarTitle([.gpu], in: store(), unit: .celsius) == "—")
    }
    @Test func alertUsesWorstLevelIncludingWatchedMetrics() {
        let s = MetricsStore()
        var snap = Snapshot()
        snap.cpu = CPUReading(total: 0.1, clusters: [], cores: [0.1])
        snap.sensors = SensorReading(groups: [.cpu: GroupTemperature(average: 90, maximum: 95)], fans: [])
        s.apply(snap)
        #expect(MetricSummary.alertLevel(in: s) == .critical)
        #expect(MetricSummary.alertLevel(in: store()) == .normal)
    }
    @Test func menuBarSelectionIsCappedAtTwo() {
        #expect(MetricSummary.clampMenuBar([.cpu, .memory, .sensors]) == [.cpu, .memory])
        #expect(MetricSummary.clampMenuBar([]) == [.cpu])
    }
}

@MainActor
struct MetricDetailRowsTests {
    @Test func batteryRows() {
        let s = MetricsStore()
        var snap = Snapshot()
        snap.battery = BatteryReading(percent: 80, isCharging: false, isPluggedIn: true, cycleCount: 6, designCycleCount: 1000,
                                      health: 0.95, minutesRemaining: nil, systemWatts: 5.4, batteryWatts: nil, adapterWatts: 60)
        s.apply(snap)
        let rows = MetricSummary.details(for: .battery, in: s, unit: .celsius)
        #expect(rows.contains(DetailRow(title: "Ciclos", value: "6 de 1000")))
        #expect(rows.contains(DetailRow(title: "Saúde", value: "95%")))
        #expect(rows.contains(DetailRow(title: "Estado", value: "Na tomada")))
        #expect(rows.contains(DetailRow(title: "Carregador", value: "60 W")))
    }
    @Test func sensorRowsHaveGroupsAndFans() {
        let s = MetricsStore()
        var snap = Snapshot()
        snap.sensors = SensorReading(groups: [.cpu: GroupTemperature(average: 50, maximum: 88)],
                                     fans: [FanReading(rpm: 2312, minRPM: 0, maxRPM: 7826)])
        s.apply(snap)
        let rows = MetricSummary.details(for: .sensors, in: s, unit: .celsius)
        #expect(rows.first == DetailRow(title: "CPU", value: "50° · máx 88°", level: .critical))
        #expect(rows.last == DetailRow(title: "Ventoinha 1", value: "2312 rpm"))
    }
    @Test func emptyStoreGivesPlaceholder() {
        #expect(MetricSummary.details(for: .gpu, in: MetricsStore(), unit: .celsius) == [DetailRow(title: "Coletando…", value: "")])
    }
}
